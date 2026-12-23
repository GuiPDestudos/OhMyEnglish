import type { FastifyInstance, preHandlerHookHandler } from "fastify";
import { z } from "zod";
import { TtlCache } from "./cache.js";
import { searchWikimedia, type WebImage } from "./wikimedia.js";

const CACHE_OK = "private, max-age=86400";
const EMPTY_TTL_MS = 5 * 60 * 1000;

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

export interface ImagesRoutesDeps {
  fetchImpl?: typeof fetch;
}

export async function imagesRoutes(app: FastifyInstance, deps: ImagesRoutesDeps): Promise<void> {
  const cache = new TtlCache<WebImage[]>(24 * 3600 * 1000, 500);
  // Requisições simultâneas para a mesma busca dividem uma única chamada ao Wikimedia.
  const inFlight = new Map<string, Promise<WebImage[]>>();

  app.get("/images", {
      preHandler: [
        app.authenticate,
        app.rateLimit({ max: 30, timeWindow: "1 minute", keyGenerator: (req) => String(req.user.sub) }) as unknown as preHandlerHookHandler,
      ],
    }, async (req, reply) => {
    const { q } = QuerySchema.parse(req.query);
    const key = q.toLowerCase();

    const hit = cache.get(key);
    if (hit) {
      return reply.header("Cache-Control", hit.length > 0 ? CACHE_OK : "no-store").send({ images: hit });
    }
    try {
      let pending = inFlight.get(key);
      if (!pending) {
        pending = searchWikimedia(q, deps.fetchImpl ?? globalThis.fetch).finally(() => inFlight.delete(key));
        inFlight.set(key, pending);
      }
      const images = await pending;
      cache.set(key, images, images.length === 0 ? EMPTY_TTL_MS : undefined);
      return reply.header("Cache-Control", images.length > 0 ? CACHE_OK : "no-store").send({ images });
    } catch (err) {
      // Falha do Wikimedia não pode travar a aula: o app mostra emoji + texto. Não cacheia o erro.
      req.log.warn({ err: (err as Error).message, q }, "wikimedia search failed");
      return reply.header("Cache-Control", "no-store").send({ images: [] });
    }
  });
}
