import { z } from "zod";
import type { Db } from "../db.js";
import type { WebImage } from "./wikimedia.js";

const MAX_ROWS = 5000;

const ImagesSchema = z.array(
  z.object({ url: z.string(), thumbUrl: z.string(), title: z.string(), author: z.string(), license: z.string() }),
);

/** Cache das buscas em SQLite. Linha vencida ou corrompida vale como ausente. */
export class ImageStore {
  constructor(
    private readonly db: Db,
    private readonly now: () => number = Date.now,
    private readonly maxRows: number = MAX_ROWS,
  ) {}

  get(query: string): { images: WebImage[]; ttlMs: number } | undefined {
    const row = this.db.prepare("SELECT images, expires_at FROM image_cache WHERE query = ?").get(query) as
      | { images: string; expires_at: string }
      | undefined;
    if (!row) return undefined;
    const ttlMs = Date.parse(row.expires_at) - this.now();
    if (!(ttlMs > 0)) return undefined; // também cobre data ilegível (NaN)
    try {
      const parsed = ImagesSchema.safeParse(JSON.parse(row.images));
      return parsed.success ? { images: parsed.data, ttlMs } : undefined;
    } catch {
      return undefined;
    }
  }

  set(query: string, images: WebImage[], ttlMs: number): void {
    this.db
      .prepare("INSERT OR REPLACE INTO image_cache (query, images, expires_at) VALUES (?, ?, ?)")
      .run(query, JSON.stringify(images), new Date(this.now() + ttlMs).toISOString());
    // Passou do limite: saem as que vencem antes.
    this.db
      .prepare(
        `DELETE FROM image_cache WHERE query IN (
           SELECT query FROM image_cache ORDER BY expires_at
           LIMIT max((SELECT COUNT(*) FROM image_cache) - ?, 0))`,
      )
      .run(this.maxRows);
  }
}
