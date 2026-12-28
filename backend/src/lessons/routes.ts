import type { FastifyInstance } from "fastify";
import type { Content } from "../content/loader.js";
import type { Track } from "../content/schema.js";
import type { Db } from "../db.js";
import { ApiError } from "../errors.js";
import { isUnlocked, loadProgress } from "./unlock.js";

export interface LessonsRoutesDeps {
  db: Db;
  content: Content;
}

export async function lessonsRoutes(app: FastifyInstance, deps: LessonsRoutesDeps): Promise<void> {
  const { db, content } = deps;

  const summary = (t: Track) => ({
    id: t.id,
    title: t.title,
    emoji: t.emoji,
    description: t.description,
    color: t.color,
    lessonCount: content.lessonsByTrack.get(t.id)?.length ?? 0,
  });

  app.get("/tracks", { preHandler: app.authenticate }, async () => ({
    tracks: content.tracks.map(summary),
  }));

  app.get<{ Params: { trackId: string } }>("/tracks/:trackId", { preHandler: app.authenticate }, async (req) => {
    const track = content.tracks.find((t) => t.id === req.params.trackId);
    if (!track) throw new ApiError(404, "NOT_FOUND", "Trilha não encontrada.");
    const progress = loadProgress(db, req.user.sub);
    const lessons = (content.lessonsByTrack.get(track.id) ?? []).map((l) => ({
      id: l.id,
      title: l.title,
      order: l.order,
      level: l.level,
      locked: !isUnlocked(l, progress, content),
      bestStars: progress.get(l.id) ?? 0,
      unit: Math.ceil(l.order / 10),
      kind: l.kind,
    }));
    const units = track.units.map((u, i) => ({ number: i + 1, title: u.title }));
    return { track: summary(track), units, lessons };
  });

  app.get<{ Params: { lessonId: string } }>("/lessons/:lessonId", { preHandler: app.authenticate }, async (req) => {
    const lesson = content.lessons.get(req.params.lessonId);
    if (!lesson) throw new ApiError(404, "NOT_FOUND", "Aula não encontrada.");
    if (!isUnlocked(lesson, loadProgress(db, req.user.sub), content)) {
      throw new ApiError(403, "LESSON_LOCKED", "Conclua a lição anterior com pelo menos 1 estrela.");
    }
    return { lesson };
  });
}
