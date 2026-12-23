import type { FastifyInstance, preHandlerHookHandler } from "fastify";
import { z } from "zod";
import type { Content } from "../content/loader.js";
import type { Db } from "../db.js";
import { ApiError } from "../errors.js";
import { isUnlocked, loadProgress } from "../lessons/unlock.js";
import { starsFor, xpFor } from "./scoring.js";
import { TzQuerySchema } from "../auth/routes.js";
import { effectiveStreak, localDate, nextStreak } from "./streak.js";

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

interface UserState {
  xp: number;
  streak: number;
  last_active_date: string | null;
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
        const correct = lesson.quiz.filter(
          (q) => Object.hasOwn(body.answers, q.id) && body.answers[q.id] === q.answer,
        ).length;
        const total = lesson.quiz.length;
        const stars = starsFor(correct, total);

        const prevStars = progress.get(lesson.id) ?? 0;
        const now = new Date();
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

        const user = db
          .prepare("SELECT xp, streak, last_active_date FROM users WHERE id = ?")
          .get(userId) as UserState;
        let { streak } = user;
        if (stars >= 1) {
          const today = localDate(new Date(), body.tzOffsetMinutes);
          streak = nextStreak(user.last_active_date, today, user.streak);
          db.prepare("UPDATE users SET xp = xp + ?, streak = ?, last_active_date = ? WHERE id = ?").run(
            xpEarned,
            streak,
            today,
            userId,
          );
        }

        let unlockedLessonId: string | null = null;
        if (prevStars === 0 && stars >= 1) {
          unlockedLessonId =
            content.lessonsByTrack.get(lesson.trackId)?.find((l) => l.order === lesson.order + 1)?.id ?? null;
        }

        return { correct, total, stars, xpEarned, totalXp: user.xp + xpEarned, streak, unlockedLessonId };
      });

      return { result: run() };
    },
  );

  app.get("/me/progress", { preHandler: app.authenticate }, async (req) => {
    const { tzOffsetMinutes } = TzQuerySchema.parse(req.query);
    const user = db.prepare("SELECT xp, streak, last_active_date FROM users WHERE id = ?").get(req.user.sub) as UserState;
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
    const streak = effectiveStreak(user.last_active_date, localDate(new Date(), tzOffsetMinutes), user.streak);
    return { xp: user.xp, streak, lessonsCompleted, tracks };
  });
}
