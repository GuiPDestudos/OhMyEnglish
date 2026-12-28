import type { Db } from "../db.js";

export interface UserRow {
  id: number;
  name: string;
  email: string;
  password_hash: string;
  xp: number;
  streak: number;
  last_active_date: string | null;
  selected_track_id: string | null;
  created_at: string;
  daily_goal: number;
  daily_xp: number;
  daily_xp_date: string | null;
}

export interface PublicUser {
  id: number;
  name: string;
  email: string;
  xp: number;
  streak: number;
  selectedTrackId: string | null;
  dailyGoal: number;
}

export class UsersRepo {
  constructor(private readonly db: Db) {}

  create(input: { name: string; email: string; passwordHash: string }): UserRow {
    const info = this.db
      .prepare("INSERT INTO users (name, email, password_hash) VALUES (?, ?, ?)")
      .run(input.name, input.email, input.passwordHash);
    return this.findById(Number(info.lastInsertRowid))!;
  }

  findByEmail(email: string): UserRow | undefined {
    return this.db.prepare("SELECT * FROM users WHERE email = ?").get(email) as UserRow | undefined;
  }

  findById(id: number): UserRow | undefined {
    return this.db.prepare("SELECT * FROM users WHERE id = ?").get(id) as UserRow | undefined;
  }

  setSelectedTrack(id: number, trackId: string): void {
    this.db.prepare("UPDATE users SET selected_track_id = ? WHERE id = ?").run(trackId, id);
  }

  setDailyGoal(id: number, dailyGoal: number): void {
    this.db.prepare("UPDATE users SET daily_goal = ? WHERE id = ?").run(dailyGoal, id);
  }

  toPublic(row: UserRow): PublicUser {
    return {
      id: row.id,
      name: row.name,
      email: row.email,
      xp: row.xp,
      streak: row.streak,
      selectedTrackId: row.selected_track_id,
      dailyGoal: row.daily_goal,
    };
  }
}
