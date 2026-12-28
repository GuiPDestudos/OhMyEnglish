import Fastify, { type FastifyInstance } from "fastify";
import cors from "@fastify/cors";
import rateLimit from "@fastify/rate-limit";
import { authPlugin } from "./auth/plugin.js";
import { authRoutes } from "./auth/routes.js";
import { loadContent, type Content } from "./content/loader.js";
import { openDb, type Db } from "./db.js";
import { lessonsRoutes } from "./lessons/routes.js";
import { progressRoutes } from "./progress/routes.js";
import { reviewRoutes } from "./review/routes.js";
import { imagesRoutes, type ImagesOptions } from "./images/routes.js";
import { errorHandler, notFoundHandler } from "./errors.js";
import { UsersRepo } from "./users/repo.js";

export interface BuildAppOptions {
  dbPath: string;
  jwtSecret: string;
  fetchImpl?: typeof fetch;
  logger?: boolean;
  /** Origens CORS permitidas. Vazio/ausente = CORS desligado (app só mobile). */
  corsOrigins?: string[];
  /** Pasta de conteúdo (padrão: backend/content). */
  contentDir?: string;
  /** Relógio e limites da busca de imagens (só para testes). */
  images?: ImagesOptions;
}

declare module "fastify" {
  interface FastifyInstance {
    db: Db;
    content: Content;
  }
}

export async function buildApp(opts: BuildAppOptions): Promise<FastifyInstance> {
  const app = Fastify({ logger: opts.logger ?? false });

  app.setErrorHandler(errorHandler);
  app.setNotFoundHandler(notFoundHandler);

  if (opts.corsOrigins && opts.corsOrigins.length > 0) {
    await app.register(cors, { origin: opts.corsOrigins });
  }
  await app.register(rateLimit, { global: false });

  const db = openDb(opts.dbPath);
  const content = loadContent(opts.contentDir);
  app.decorate("db", db);
  app.decorate("content", content);
  app.addHook("onClose", async () => {
    db.close();
  });

  const users = new UsersRepo(db);
  await app.register(authPlugin, { jwtSecret: opts.jwtSecret, users });

  app.get("/health", async () => ({ status: "ok" }));
  await app.register(authRoutes, { users, content });
  await app.register(lessonsRoutes, { db, content });
  await app.register(progressRoutes, { db, content });
  await app.register(reviewRoutes, { db, content });
  await app.register(imagesRoutes, { db, fetchImpl: opts.fetchImpl, ...opts.images });

  return app;
}
