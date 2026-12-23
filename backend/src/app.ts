import Fastify, { type FastifyInstance } from "fastify";
import cors from "@fastify/cors";
import rateLimit from "@fastify/rate-limit";
import { errorHandler, notFoundHandler } from "./errors.js";

export interface BuildAppOptions {
  dbPath: string;
  jwtSecret: string;
  fetchImpl?: typeof fetch;
  logger?: boolean;
}

export async function buildApp(opts: BuildAppOptions): Promise<FastifyInstance> {
  const app = Fastify({ logger: opts.logger ?? false });

  app.setErrorHandler(errorHandler);
  app.setNotFoundHandler(notFoundHandler);

  await app.register(cors, { origin: true });
  await app.register(rateLimit, { global: false });

  app.get("/health", async () => ({ status: "ok" }));

  return app;
}
