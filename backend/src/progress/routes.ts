import type { FastifyInstance, preHandlerHookHandler } from "fastify";
import { z } from "zod";
import type { Content } from "../content/loader.js";
import type { Db } from "../db.js";
import { ApiError } from "../errors.js";
import { isUnlocked, loadProgress } from "../lessons/unlock.js";
import { gradeSpeech } from "../lessons/speech.js";
import { dueItems, recordMistakes } from "../review/items.js";
import { creditActivity, dailyXpOn, readActivity } from "./credit.js";
import { starsFor, xpFor } from "./scoring.js";
import { TzQuerySchema } from "../auth/routes.js";
import { effectiveStreak, localDate } from "./streak.js";

const REPEAT_XP_COOLDOWN_MS = 20 * 3600 * 1000;

const CompleteSchema = z.object({
  answers: z
    .record(z.string().max(60), z.string().max(200))
    .refine((a) => Object.keys(a).length <= 50, "answers com mais de 50 chaves"),
  tzOffsetMinutes: z.number().int().min(-720).max(840),
});

export interface ProgressRoutesDeps {
  db: Db;
  content: Content;
}

export async function progressRoutes(app: FastifyInstance, deps: ProgressRoutesDeps): Promise<void> {
  const { db, content } = deps;

  app.post<{ Params: { lessonId: string } }>(
    "/lessons/:lessonId/complete",
    {
      preHandler: [
        app.authenticate,
        app.rateLimit({ max: 20, timeWindow: "1 minute", keyGenerator: (req) => String(req.user.sub) }) as unknown as preHandlerHookHandler,
      ],
    },
    async (req) => {
      const body = CompleteSchema.parse(req.body);
      const lesson = content.lessons.get(req.params.lessonId);
      if (!lesson) throw new ApiError(404, "NOT_FOUND", "Aula não encontrada.");
      const userId = req.user.sub;

      const run = db.transaction(() => {
        const progress = loadProgress(db, userId);
        if (!isUnlocked(lesson, progress, content)) {
          throw new ApiError(403, "LESSON_LOCKED", "Conclua a lição anterior com pelo menos 1 estrela.");
        }

        // A nota oficial é calculada aqui: respostas a questões inexistentes são ignoradas,
        // questão sem resposta conta como errada.
        const answer = (id: string) => (Object.hasOwn(body.answers, id) ? body.answers[id]! : undefined);
        const now = new Date();
        let correct: number;
        let total: number;
        if (lesson.kind === "conversation") {
          const { turns } = lesson.conversation;
          correct = turns.filter((t) => gradeSpeech(answer(t.id) ?? "", t.answers).exact).length;
          total = turns.length;
        } else {
          const wrong = lesson.quiz.filter((q) => answer(q.id) !== q.answer);
          total = lesson.quiz.length;
          correct = total - wrong.length;
          recordMistakes(db, userId, lesson.id, wrong.map((q) => q.vocabId), now);
        }
        const stars = starsFor(correct, total);

        const prevStars = progress.get(lesson.id) ?? 0;
        const nowIso = now.toISOString();
        const firstCompletion = prevStars === 0 && stars >= 1;
        // Repetição só rende XP se a última concessão nesta lição foi há mais de 20h (anti-farm).
        const lastXpAt = (
          db
            .prepare("SELECT last_xp_at FROM lesson_progress WHERE user_id = ? AND lesson_id = ?")
            .get(userId, lesson.id) as { last_xp_at: string | null } | undefined
        )?.last_xp_at;
        const repeatEligible =
          !lastXpAt || now.getTime() - new Date(lastXpAt).getTime() > REPEAT_XP_COOLDOWN_MS;
        const xpEarned = firstCompletion || repeatEligible ? xpFor(correct, stars, firstCompletion) : 0;

        db.prepare(
          `INSERT INTO lesson_progress (user_id, lesson_id, best_stars, best_correct, attempts, last_attempt_at, last_xp_at)
           VALUES (?, ?, ?, ?, 1, ?, ?)
           ON CONFLICT(user_id, lesson_id) DO UPDATE SET
             best_stars = MAX(best_stars, excluded.best_stars),
             best_correct = MAX(best_correct, excluded.best_correct),
             attempts = attempts + 1,
             last_attempt_at = excluded.last_attempt_at,
             last_xp_at = COALESCE(excluded.last_xp_at, last_xp_at)`,
        ).run(userId, lesson.id, stars, correct, nowIso, xpEarned > 0 ? nowIso : null);

        const activity = creditActivity(db, userId, {
          counts: stars >= 1,
          xp: xpEarned,
          tzOffsetMinutes: body.tzOffsetMinutes,
          now,
        });

        let unlockedLessonId: string | null = null;
        if (prevStars === 0 && stars >= 1) {
          unlockedLessonId =
            content.lessonsByTrack.get(lesson.trackId)?.find((l) => l.order === lesson.order + 1)?.id ?? null;
        }

        const { totalXp, streak, dailyXp, dailyGoal } = activity;
        return { correct, total, stars, xpEarned, totalXp, streak, unlockedLessonId, dailyXp, dailyGoal };
      });

      return { result: run() };
    },
  );

  app.get("/me/progress", { preHandler: app.authenticate }, async (req) => {
    const { tzOffsetMinutes } = TzQuerySchema.parse(req.query);
    const user = readActivity(db, req.user.sub);
    const progress = loadProgress(db, req.user.sub);
    const tracks = content.tracks.map((t) => {
      const lessons = content.lessonsByTrack.get(t.id) ?? [];
      return {
        trackId: t.id,
        completed: lessons.filter((l) => (progress.get(l.id) ?? 0) >= 1).length,
        total: lessons.length,
      };
    });
    const lessonsCompleted = tracks.reduce((n, t) => n + t.completed, 0);
    const now = new Date();
    const today = localDate(now, tzOffsetMinutes);
    return {
      xp: user.xp,
      streak: effectiveStreak(user.last_active_date, today, user.streak),
      lessonsCompleted,
      tracks,
      dailyXp: dailyXpOn(user, today),
      dailyGoal: user.daily_goal,
      reviewCount: dueItems(db, content, req.user.sub, now).length,
    };
  });
}
