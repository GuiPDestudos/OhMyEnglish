import type { Db } from "../db.js";
import { localDate, nextStreak } from "./streak.js";

export interface ActivityRow {
  xp: number;
  streak: number;
  last_active_date: string | null;
  daily_goal: number;
  daily_xp: number;
  daily_xp_date: string | null;
}

export function readActivity(db: Db, userId: number): ActivityRow {
  return db
    .prepare("SELECT xp, streak, last_active_date, daily_goal, daily_xp, daily_xp_date FROM users WHERE id = ?")
    .get(userId) as ActivityRow;
}

/** XP ganho no dia `today` (0 se o último ganho foi em outro dia). */
export function dailyXpOn(row: ActivityRow, today: string): number {
  return row.daily_xp_date === today ? row.daily_xp : 0;
}

/**
 * Único ponto que credita XP, sequência e meta diária (aula e revisão). `counts` diz se a atividade vale
 * (passou na aula / acertou algo na revisão); sem isso nada é gravado. Chame dentro de uma transação.
 */
export function creditActivity(
  db: Db,
  userId: number,
  input: { counts: boolean; xp: number; tzOffsetMinutes: number; now: Date },
): { totalXp: number; streak: number; dailyXp: number; dailyGoal: number } {
  const row = readActivity(db, userId);
  const today = localDate(input.now, input.tzOffsetMinutes);
  let totalXp = row.xp;
  let streak = row.streak;
  let dailyXp = dailyXpOn(row, today);
  if (input.counts) {
    totalXp += input.xp;
    dailyXp += input.xp;
    streak = nextStreak(row.last_active_date, today, row.streak);
    db.prepare(
      "UPDATE users SET xp = ?, streak = ?, last_active_date = ?, daily_xp = ?, daily_xp_date = ? WHERE id = ?",
    ).run(totalXp, streak, today, dailyXp, today, userId);
  }
  return { totalXp, streak, dailyXp, dailyGoal: row.daily_goal };
}
