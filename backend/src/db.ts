import Database from "better-sqlite3";
import { mkdirSync } from "node:fs";
import path from "node:path";

export type Db = Database.Database;

// Cada item é uma migração; o índice + 1 é a versão. Nunca edite uma já publicada: adicione outra.
type Migration = string | ((db: Db) => void);

const MIGRATIONS: Migration[] = [
  `
  CREATE TABLE users (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    password_hash TEXT NOT NULL,
    xp INTEGER NOT NULL DEFAULT 0 CHECK(xp >= 0),
    streak INTEGER NOT NULL DEFAULT 0 CHECK(streak >= 0),
    last_active_date TEXT,
    selected_track_id TEXT,
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
  );
  CREATE TABLE lesson_progress (
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    lesson_id TEXT NOT NULL,
    best_stars INTEGER NOT NULL CHECK(best_stars BETWEEN 0 AND 3),
    best_correct INTEGER NOT NULL,
    attempts INTEGER NOT NULL,
    last_attempt_at TEXT NOT NULL,
    PRIMARY KEY(user_id, lesson_id)
  );
  `,
  // v2: quando o usuário ganhou XP nesta lição pela última vez (limita XP de repetição).
  (db) => {
    const cols = db.prepare("PRAGMA table_info(lesson_progress)").all() as { name: string }[];
    if (!cols.some((c) => c.name === "last_xp_at")) {
      db.exec("ALTER TABLE lesson_progress ADD COLUMN last_xp_at TEXT");
    }
  },
  // v3: meta diária de XP e revisão das palavras erradas.
  `
  ALTER TABLE users ADD COLUMN daily_goal INTEGER NOT NULL DEFAULT 100 CHECK(daily_goal IN (50, 100, 200));
  ALTER TABLE users ADD COLUMN daily_xp INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE users ADD COLUMN daily_xp_date TEXT;
  CREATE TABLE review_items (
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    lesson_id TEXT NOT NULL,
    vocab_id TEXT NOT NULL,
    box INTEGER NOT NULL CHECK(box BETWEEN 0 AND 1),
    due_at TEXT NOT NULL,
    PRIMARY KEY(user_id, lesson_id, vocab_id)
  );
  CREATE INDEX review_items_due ON review_items (user_id, due_at);
  `,
  // v4: cache das buscas de imagem, para não repetir chamadas ao Wikimedia a cada reinício.
  `
  CREATE TABLE image_cache (query TEXT PRIMARY KEY, images TEXT NOT NULL, expires_at TEXT NOT NULL);
  `,
];

export function openDb(dbPath: string): Db {
  if (dbPath !== ":memory:") mkdirSync(path.dirname(path.resolve(dbPath)), { recursive: true });
  const db = new Database(dbPath);
  db.pragma("foreign_keys = ON");
  if (dbPath !== ":memory:") db.pragma("journal_mode = WAL");
  migrate(db);
  return db;
}

function migrate(db: Db): void {
  db.exec("CREATE TABLE IF NOT EXISTS schema_version (version INTEGER NOT NULL)");
  const row = db.prepare("SELECT MAX(version) AS v FROM schema_version").get() as { v: number | null };
  const current = row.v ?? 0;
  for (let v = current; v < MIGRATIONS.length; v++) {
    const apply = db.transaction(() => {
      const m = MIGRATIONS[v]!;
      if (typeof m === "string") db.exec(m);
      else m(db);
      db.prepare("INSERT INTO schema_version (version) VALUES (?)").run(v + 1);
    });
    apply();
  }
}
