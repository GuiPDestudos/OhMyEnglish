import type { FastifyInstance, preHandlerHookHandler } from "fastify";
import { z } from "zod";
import { TtlCache } from "./cache.js";
import { searchWikimedia, type WebImage } from "./wikimedia.js";

const QuerySchema = z.object({ q: z.string().trim().min(1).max(80) });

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
      return reply.header("Cache-Control", "public, max-age=86400").send({ images: hit });
    }
    try {
      let pending = inFlight.get(key);
      if (!pending) {
        pending = searchWikimedia(q, deps.fetchImpl ?? globalThis.fetch).finally(() => inFlight.delete(key));
        inFlight.set(key, pending);
      }
      const images = await pending;
      cache.set(key, images);
      return reply.header("Cache-Control", "public, max-age=86400").send({ images });
    } catch (err) {
      // Falha do Wikimedia não pode travar a aula: o app mostra emoji + texto. Não cacheia o erro.
      req.log.warn({ err: (err as Error).message, q }, "wikimedia search failed");
      return reply.header("Cache-Control", "no-store").send({ images: [] });
    }
  });
}
