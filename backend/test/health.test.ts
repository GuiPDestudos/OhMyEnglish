import { afterEach, describe, expect, it } from "vitest";
import type { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";
import { loadConfig } from "../src/config.js";

describe("skeleton", () => {
  let app: FastifyInstance | undefined;
  afterEach(async () => {
    await app?.close();
    app = undefined;
  });

  it("GET /health -> 200 ok", async () => {
    app = await buildApp({ dbPath: ":memory:", jwtSecret: "t" });
    const res = await app.inject({ method: "GET", url: "/health" });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({ status: "ok" });
  });

  it("rota inexistente -> 404 NOT_FOUND no formato global", async () => {
    app = await buildApp({ dbPath: ":memory:", jwtSecret: "t" });
    const res = await app.inject({ method: "GET", url: "/nope" });
    expect(res.statusCode).toBe(404);
    expect(res.json().error.code).toBe("NOT_FOUND");
    expect(typeof res.json().error.message).toBe("string");
  });

  it("loadConfig exige JWT_SECRET em produção", () => {
    expect(() => loadConfig({ NODE_ENV: "production" })).toThrow();
  });

  it("loadConfig aplica defaults", () => {
    const c = loadConfig({});
    expect(c.port).toBe(3000);
    expect(c.dbPath).toBe("./data/ohmyenglish.db");
    expect(c.jwtSecret).toBe("dev-secret-change-me");
  });
});
