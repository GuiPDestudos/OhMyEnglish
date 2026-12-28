import type { Content } from "../content/loader.js";
import type { Lesson } from "../content/schema.js";
import type { Db } from "../db.js";

/**
 * A primeira de cada unidade (1, 11, 21...) é sempre livre; a lição N livre se a N-1 da mesma trilha tem
 * pelo menos 1 estrela.
 */
export function isUnlocked(lesson: Lesson, progress: Map<string, number>, content: Content): boolean {
  if (lesson.order % 10 === 1) return true;
  // A lista é ordenada e contígua (validado na carga): a anterior está no índice order - 2.
  const prev = content.lessonsByTrack.get(lesson.trackId)?.[lesson.order - 2];
  if (!prev) return false;
  return (progress.get(prev.id) ?? 0) >= 1;
}

/** lessonId -> melhor número de estrelas do usuário. */
export function loadProgress(db: Db, userId: number): Map<string, number> {
  const rows = db
    .prepare("SELECT lesson_id, best_stars FROM lesson_progress WHERE user_id = ?")
    .all(userId) as { lesson_id: string; best_stars: number }[];
  return new Map(rows.map((r) => [r.lesson_id, r.best_stars]));
}
