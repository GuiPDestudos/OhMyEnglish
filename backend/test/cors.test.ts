import { afterEach, describe, expect, it } from "vitest";
import type { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";

let app: FastifyInstance;
afterEach(async () => {
  await app.close();
});

const hit = () =>
  app.inject({ method: "GET", url: "/health", headers: { origin: "http://evil.test" } });

describe("CORS", () => {
  it("desligado por padrão", async () => {
    app = await buildApp({ dbPath: ":memory:", jwtSecret: "t" });
    expect((await hit()).headers["access-control-allow-origin"]).toBeUndefined();
  });
  it("ligado só para as origens configuradas", async () => {
    app = await buildApp({ dbPath: ":memory:", jwtSecret: "t", corsOrigins: ["http://ok.test"] });
    expect((await hit()).headers["access-control-allow-origin"]).toBeUndefined();
    const ok = await app.inject({ method: "GET", url: "/health", headers: { origin: "http://ok.test" } });
    expect(ok.headers["access-control-allow-origin"]).toBe("http://ok.test");
  });
});
