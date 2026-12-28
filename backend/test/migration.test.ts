import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import Database from "better-sqlite3";
import { describe, expect, it } from "vitest";
import { openDb } from "../src/db.js";

/** Banco como a v1 publicada o deixava (esquema v2), com progresso. */
function v2Database(file: string): void {
  const db = new Database(file);
  db.exec(`
    CREATE TABLE users (
      id INTEGER PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL UNIQUE COLLATE NOCASE, password_hash TEXT NOT NULL,
      xp INTEGER NOT NULL DEFAULT 0 CHECK(xp >= 0), streak INTEGER NOT NULL DEFAULT 0 CHECK(streak >= 0),
      last_active_date TEXT, selected_track_id TEXT, created_at TEXT NOT NULL DEFAULT (datetime('now'))
    );
    CREATE TABLE lesson_progress (
      user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, lesson_id TEXT NOT NULL,
      best_stars INTEGER NOT NULL CHECK(best_stars BETWEEN 0 AND 3), best_correct INTEGER NOT NULL,
      attempts INTEGER NOT NULL, last_attempt_at TEXT NOT NULL, last_xp_at TEXT, PRIMARY KEY(user_id, lesson_id)
    );
    CREATE TABLE schema_version (version INTEGER NOT NULL);
    INSERT INTO schema_version VALUES (1), (2);
    INSERT INTO users (name, email, password_hash, xp, streak, selected_track_id) VALUES ('a', 'a@x', 'h', 78, 4, 'tech');
    INSERT INTO lesson_progress VALUES (1, 'basics-01', 3, 5, 2, 'now', 'now'), (1, 'tech-01', 1, 3, 1, 'now', NULL);
  `);
  db.close();
}

describe("migração v3", () => {
  it("preserva usuário e estrelas, aplica padrões e é idempotente", () => {
    const file = path.join(mkdtempSync(path.join(tmpdir(), "ome-db-")), "v2.db");
    v2Database(file);
    for (let i = 0; i < 2; i++) {
      const db = openDb(file);
      expect(db.prepare("SELECT MAX(version) v FROM schema_version").get()).toEqual({ v: 4 });
      expect(db.prepare("SELECT xp, streak, daily_goal, daily_xp, daily_xp_date FROM users").get()).toEqual({
        xp: 78, streak: 4, daily_goal: 100, daily_xp: 0, daily_xp_date: null,
      });
      expect(db.prepare("SELECT lesson_id, best_stars FROM lesson_progress ORDER BY lesson_id").all()).toEqual([
        { lesson_id: "basics-01", best_stars: 3 },
        { lesson_id: "tech-01", best_stars: 1 },
      ]);
      db.close();
    }
  });

  it("restrições: meta, box, chave única e cascata", () => {
    const db = openDb(":memory:");
    db.exec("INSERT INTO users (name, email, password_hash) VALUES ('a', 'a@x', 'h')");
    expect(() => db.exec("UPDATE users SET daily_goal = 75")).toThrow(/CHECK/);
    const add = "INSERT INTO review_items (user_id, lesson_id, vocab_id, box, due_at) VALUES ";
    db.exec(`${add} (1, 'l', 'v1', 0, 'x')`);
    expect(() => db.exec(`${add} (1, 'l', 'v1', 1, 'x')`)).toThrow(/UNIQUE/);
    expect(() => db.exec(`${add} (1, 'l', 'v2', 2, 'x')`)).toThrow(/CHECK/);
    expect(() => db.exec(`${add} (9, 'l', 'v1', 0, 'x')`)).toThrow(/FOREIGN KEY/);
    db.exec("DELETE FROM users");
    expect(db.prepare("SELECT COUNT(*) c FROM review_items").get()).toEqual({ c: 0 });
    db.close();
  });
});
