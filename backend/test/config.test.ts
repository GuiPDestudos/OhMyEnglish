import { mkdtempSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { loadConfig } from "../src/config.js";

const tmp = () => mkdtempSync(path.join(tmpdir(), "ome-cfg-"));

describe("loadConfig: JWT_SECRET", () => {
  it("produção sem JWT_SECRET lança", () => {
    expect(() => loadConfig({ NODE_ENV: "production", DB_PATH: ":memory:" })).toThrow();
  });
  it("segredo com menos de 32 caracteres é rejeitado", () => {
    expect(() => loadConfig({ JWT_SECRET: "curto", DB_PATH: ":memory:" })).toThrow(/32/);
  });
  it("segredo com 32+ caracteres é aceito", () => {
    expect(loadConfig({ JWT_SECRET: "x".repeat(32), DB_PATH: ":memory:" }).jwtSecret).toBe("x".repeat(32));
  });
  it(":memory: usa segredo efêmero (diferente a cada chamada, >= 32 chars)", () => {
    const a = loadConfig({ DB_PATH: ":memory:" }).jwtSecret;
    const b = loadConfig({ DB_PATH: ":memory:" }).jwtSecret;
    expect(a).not.toBe(b);
    expect(a.length).toBeGreaterThanOrEqual(32);
  });
  it("gera .jwt-secret (0600) ao lado do banco e reutiliza na próxima subida", () => {
    const dir = tmp();
    const env = { DB_PATH: path.join(dir, "sub", "db.sqlite") };
    const a = loadConfig(env).jwtSecret;
    const file = path.join(dir, "sub", ".jwt-secret");
    expect(readFileSync(file, "utf8").trim()).toBe(a);
    expect(statSync(file).mode & 0o777).toBe(0o600);
    expect(a).toMatch(/^[A-Za-z0-9_-]{64}$/); // 48 bytes em base64url
    expect(loadConfig(env).jwtSecret).toBe(a);
  });
  it("arquivo existente curto demais é regenerado", () => {
    const dir = tmp();
    writeFileSync(path.join(dir, ".jwt-secret"), "abc");
    const s = loadConfig({ DB_PATH: path.join(dir, "db.sqlite") }).jwtSecret;
    expect(s.length).toBeGreaterThanOrEqual(32);
  });
});

describe("loadConfig: demais", () => {
  it("defaults de porta, host e dbPath", () => {
    const c = loadConfig({ DB_PATH: ":memory:" });
    expect(c.port).toBe(3000);
    expect(c.host).toBe("127.0.0.1");
    expect(loadConfig({ DB_PATH: ":memory:", HOST: "0.0.0.0" }).host).toBe("0.0.0.0");
  });
  it("CORS_ORIGINS vira lista; ausente = []", () => {
    expect(loadConfig({ DB_PATH: ":memory:" }).corsOrigins).toEqual([]);
    expect(loadConfig({ DB_PATH: ":memory:", CORS_ORIGINS: "http://a.com, http://b.com ," }).corsOrigins).toEqual([
      "http://a.com",
      "http://b.com",
    ]);
  });
});
