import type { FastifyInstance, preHandlerHookHandler } from "fastify";
import { z } from "zod";
import type { Db } from "../db.js";
import { TtlCache } from "./cache.js";
import { fallbackQuery } from "./fallback.js";
import { OutboundQueue } from "./queue.js";
import { retryAfterMs } from "./retry.js";
import { ImageStore } from "./store.js";
import { searchWikimedia, WikimediaHttpError, type WebImage } from "./wikimedia.js";

const CACHE_OK = "private, max-age=86400";
const DAY_MS = 24 * 3600 * 1000;
const FOUND_TTL_MS = 30 * DAY_MS;
const EMPTY_TTL_MS = DAY_MS;
const MEMORY_TTL_MS = DAY_MS;

// Só letras, números, espaço, apóstrofo e hífen; o resto vira espaço. Se não sobrar nada, 400.
const QuerySchema = z.object({
  q: z
    .string()
    .trim()
    .min(1)
    .max(80)
    .transform((q) => q.replace(/[^\p{L}\p{N} '\-]/gu, " ").replace(/\s+/g, " ").trim())
    .refine((q) => q.length > 0),
});

export interface ImagesOptions {
  now?: () => number;
  minIntervalMs?: number;
  maxWaitMs?: number;
}

export interface ImagesRoutesDeps extends ImagesOptions {
  db: Db;
  fetchImpl?: typeof fetch;
}

export async function imagesRoutes(app: FastifyInstance, deps: ImagesRoutesDeps): Promise<void> {
  const now = deps.now ?? Date.now;
  const memory = new TtlCache<WebImage[]>(MEMORY_TTL_MS, 500, now);
  const store = new ImageStore(deps.db, now);
  const queue = new OutboundQueue({ minIntervalMs: deps.minIntervalMs, maxWaitMs: deps.maxWaitMs });
  // Requisições simultâneas para a mesma busca dividem uma única chamada ao Wikimedia.
  const inFlight = new Map<string, Promise<WebImage[]>>();
  // Depois de um 429/503 ninguém chama o Wikimedia até este instante.
  let pausedUntil = 0;
  const paused = () => now() < pausedUntil;

  const call = (q: string) =>
    queue.run(async () => {
      // Checado na vez de cada um: quem já estava na fila também respeita a pausa.
      if (paused()) throw new Error("wikimedia paused");
      try {
        return await searchWikimedia(q, deps.fetchImpl ?? globalThis.fetch);
      } catch (err) {
        if (err instanceof WikimediaHttpError && (err.status === 429 || err.status === 503)) {
          pausedUntil = now() + retryAfterMs(err.retryAfter, now());
        }
        throw err;
      }
    });

  async function search(q: string, key: string): Promise<WebImage[]> {
    let images = await call(q);
    const shorter = images.length === 0 ? fallbackQuery(q) : undefined;
    if (shorter) images = await call(shorter);
    const ttl = images.length > 0 ? FOUND_TTL_MS : EMPTY_TTL_MS;
    store.set(key, images, ttl);
    memory.set(key, images, Math.min(ttl, MEMORY_TTL_MS));
    return images;
  }

  function cached(key: string): WebImage[] | undefined {
    const hit = memory.get(key);
    if (hit) return hit;
    const saved = store.get(key);
    if (!saved) return undefined;
    memory.set(key, saved.images, Math.min(saved.ttlMs, MEMORY_TTL_MS));
    return saved.images;
  }

  app.get("/images", {
      preHandler: [
        app.authenticate,
        app.rateLimit({ max: 30, timeWindow: "1 minute", keyGenerator: (req) => String(req.user.sub) }) as unknown as preHandlerHookHandler,
      ],
    }, async (req, reply) => {
    const { q } = QuerySchema.parse(req.query);
    const key = q.toLowerCase();
    const send = (images: WebImage[]) =>
      reply.header("Cache-Control", images.length > 0 ? CACHE_OK : "no-store").send({ images });

    const hit = cached(key);
    if (hit) return send(hit);
    if (paused()) return send([]);
    try {
      let pending = inFlight.get(key);
      if (!pending) {
        pending = search(q, key).finally(() => inFlight.delete(key));
        inFlight.set(key, pending);
      }
      return send(await pending);
    } catch (err) {
      // Falha do Wikimedia não pode travar a aula: o app mostra emoji + texto. Não cacheia o erro.
      req.log.warn({ err: (err as Error).message, q }, "wikimedia search failed");
      return send([]);
    }
  });
}
