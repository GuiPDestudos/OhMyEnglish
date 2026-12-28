import type { Content } from "../content/loader.js";
import type { Lesson, Vocab } from "../content/schema.js";
import type { Db } from "../db.js";

// Revisão em duas caixas: erro -> caixa 0 (vence já); acerto na 0 -> caixa 1 (24h); acerto na 1 -> sai.
const BOX_ONE_DELAY_MS = 24 * 3600 * 1000;

export interface DueItem {
  lesson: Lesson;
  vocab: Vocab;
  box: number;
}

export function recordMistakes(db: Db, userId: number, lessonId: string, vocabIds: string[], now: Date): void {
  const upsert = db.prepare(
    `INSERT INTO review_items (user_id, lesson_id, vocab_id, box, due_at) VALUES (?, ?, ?, 0, ?)
     ON CONFLICT(user_id, lesson_id, vocab_id) DO UPDATE SET box = 0, due_at = excluded.due_at`,
  );
  for (const vocabId of new Set(vocabIds)) upsert.run(userId, lessonId, vocabId, now.toISOString());
}

/** Itens vencidos do usuário, mais antigos primeiro. Os que sumiram do conteúdo são ignorados. */
export function dueItems(db: Db, content: Content, userId: number, now: Date): DueItem[] {
  const rows = db
    .prepare(
      `SELECT lesson_id, vocab_id, box FROM review_items WHERE user_id = ? AND due_at <= ?
       ORDER BY due_at, lesson_id, vocab_id`,
    )
    .all(userId, now.toISOString()) as { lesson_id: string; vocab_id: string; box: number }[];
  return rows.flatMap((r) => {
    const lesson = content.lessons.get(r.lesson_id);
    const vocab = lesson?.vocab.find((v) => v.id === r.vocab_id);
    return lesson && vocab ? [{ lesson, vocab, box: r.box }] : [];
  });
}

/** Aplica o resultado de uma resposta a um item vencido. */
export function moveItem(db: Db, userId: number, item: DueItem, correct: boolean, now: Date): void {
  const key = [userId, item.lesson.id, item.vocab.id] as const;
  if (correct && item.box >= 1) {
    db.prepare("DELETE FROM review_items WHERE user_id = ? AND lesson_id = ? AND vocab_id = ?").run(...key);
    return;
  }
  const due = new Date(now.getTime() + (correct ? BOX_ONE_DELAY_MS : 0)).toISOString();
  db.prepare("UPDATE review_items SET box = ?, due_at = ? WHERE user_id = ? AND lesson_id = ? AND vocab_id = ?").run(
    correct ? 1 : 0,
    due,
    ...key,
  );
}
