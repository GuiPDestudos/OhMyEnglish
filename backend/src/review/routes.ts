import { randomInt } from "node:crypto";
import type { FastifyInstance, preHandlerHookHandler } from "fastify";
import { z } from "zod";
import type { Content } from "../content/loader.js";
import type { Db } from "../db.js";
import { creditActivity } from "../progress/credit.js";
import { dueItems, moveItem, type DueItem } from "./items.js";

const PAGE_SIZE = 10;
const DISTRACTORS = 3;
const XP_PER_HIT = 3;

const ReviewSchema = z.object({
  answers: z
    .array(z.object({ lessonId: z.string().max(60), vocabId: z.string().max(60), answer: z.string().max(200) }))
    .max(PAGE_SIZE),
  tzOffsetMinutes: z.number().int().min(-720).max(840),
});

export interface ReviewRoutesDeps {
  db: Db;
  content: Content;
}

function shuffle<T>(list: T[]): T[] {
  const out = [...list];
  for (let i = out.length - 1; i > 0; i--) {
    const j = randomInt(i + 1);
    [out[i], out[j]] = [out[j]!, out[i]!];
  }
  return out;
}

function toView({ lesson, vocab }: DueItem) {
  const others = shuffle(lesson.vocab.filter((v) => v.id !== vocab.id).map((v) => v.term)).slice(0, DISTRACTORS);
  return {
    lessonId: lesson.id,
    vocabId: vocab.id,
    term: vocab.term,
    meaningPt: vocab.meaningPt,
    emoji: vocab.emoji,
    imageQuery: vocab.imageQuery,
    example: vocab.example,
    options: shuffle([vocab.term, ...others]),
  };
}

export async function reviewRoutes(app: FastifyInstance, deps: ReviewRoutesDeps): Promise<void> {
  const { db, content } = deps;

  app.get("/me/review", { preHandler: app.authenticate }, async (req) => ({
    items: dueItems(db, content, req.user.sub, new Date()).slice(0, PAGE_SIZE).map(toView),
  }));

  app.post(
    "/me/review",
    {
      preHandler: [
        app.authenticate,
        app.rateLimit({ max: 20, timeWindow: "1 minute", keyGenerator: (req) => String(req.user.sub) }) as unknown as preHandlerHookHandler,
      ],
    },
    async (req) => {
      const body = ReviewSchema.parse(req.body);
      const userId = req.user.sub;

      const run = db.transaction(() => {
        const now = new Date();
        // Só vale o que existe e está vencido para este usuário; cada item conta uma vez.
        const due = new Map(dueItems(db, content, userId, now).map((i) => [`${i.lesson.id}\n${i.vocab.id}`, i]));
        let correct = 0;
        let total = 0;
        for (const a of body.answers) {
          const key = `${a.lessonId}\n${a.vocabId}`;
          const item = due.get(key);
          if (!item) continue;
          due.delete(key);
          const hit = a.answer === item.vocab.term;
          moveItem(db, userId, item, hit, now);
          total++;
          if (hit) correct++;
        }
        const xpEarned = correct * XP_PER_HIT;
        const { totalXp, streak, dailyXp, dailyGoal } = creditActivity(db, userId, {
          counts: correct > 0,
          xp: xpEarned,
          tzOffsetMinutes: body.tzOffsetMinutes,
          now,
        });
        const remaining = dueItems(db, content, userId, now).length;
        return { correct, total, xpEarned, totalXp, streak, dailyXp, dailyGoal, remaining };
      });

      return { result: run() };
    },
  );
}
