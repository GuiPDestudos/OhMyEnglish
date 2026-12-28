import { createHmac } from "node:crypto";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import Database from "better-sqlite3";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";
import { openDb } from "../src/db.js";

let app: FastifyInstance;

beforeEach(async () => {
  app = await buildApp({ dbPath: ":memory:", jwtSecret: "test-secret" });
});
afterEach(async () => {
  await app.close();
});

const reg = (over: Record<string, unknown> = {}) =>
  app.inject({
    method: "POST",
    url: "/auth/register",
    payload: { name: "Ana", email: "ana@x.com", password: "senha-forte-1", ...over },
  });
const login = (email: string, password: string) =>
  app.inject({ method: "POST", url: "/auth/login", payload: { email, password } });
const auth = (token: string) => ({ authorization: `Bearer ${token}` });

describe("registro", () => {
  it("201 com token e user sem password_hash", async () => {
    const res = await reg();
    expect(res.statusCode).toBe(201);
    const b = res.json();
    expect(typeof b.token).toBe("string");
    expect(b.user).toEqual({ id: expect.any(Number), name: "Ana", email: "ana@x.com", xp: 0, streak: 0, selectedTrackId: null, dailyGoal: 100 });
    expect(JSON.stringify(b)).not.toMatch(/password|hash/i);
  });

  it("e-mail duplicado com caixa diferente -> 409 EMAIL_TAKEN", async () => {
    expect((await reg({ email: "A@x.com" })).statusCode).toBe(201);
    const res = await reg({ email: "a@X.com" });
    expect(res.statusCode).toBe(409);
    expect(res.json().error.code).toBe("EMAIL_TAKEN");
  });

  it("senha de 7 caracteres -> 400 VALIDATION_ERROR", async () => {
    const res = await reg({ password: "1234567" });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("VALIDATION_ERROR");
  });

  it("nome vazio, nome com 61 chars, e-mail inválido e senha com 129 -> 400", async () => {
    for (const over of [{ name: "  " }, { name: "a".repeat(61) }, { email: "a@b" }, { password: "x".repeat(129) }]) {
      const res = await reg(over);
      expect(res.statusCode, JSON.stringify(over)).toBe(400);
    }
  });

  it("corpo ausente ou JSON quebrado -> 400 no formato de erro", async () => {
    const res = await app.inject({ method: "POST", url: "/auth/register", headers: { "content-type": "application/json" }, payload: "{oops" });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("VALIDATION_ERROR");
    const res2 = await app.inject({ method: "POST", url: "/auth/register" });
    expect(res2.statusCode).toBe(400);
  });

  it("nome com espaços nas pontas é aparado e e-mail é normalizado", async () => {
    const res = await reg({ name: "  Ana  ", email: "  ANA@X.com " });
    expect(res.json().user.name).toBe("Ana");
    expect(res.json().user.email).toBe("ana@x.com");
  });
});

describe("login", () => {
  it("ok com e-mail em outra caixa", async () => {
    await reg();
    const res = await login("ANA@x.com", "senha-forte-1");
    expect(res.statusCode).toBe(200);
    expect(typeof res.json().token).toBe("string");
  });

  it("senha errada e e-mail inexistente -> 401 com a MESMA mensagem", async () => {
    await reg();
    const a = await login("ana@x.com", "errada-errada");
    const b = await login("naoexiste@x.com", "senha-forte-1");
    expect(a.statusCode).toBe(401);
    expect(b.statusCode).toBe(401);
    expect(a.json().error.code).toBe("INVALID_CREDENTIALS");
    expect(a.json()).toEqual(b.json());
    expect(a.json().error.message).toBe("E-mail ou senha incorretos.");
  });

  it("11º login em 1 minuto -> 429 no formato de erro", async () => {
    await reg();
    for (let i = 0; i < 9; i++) {
      expect((await login("ana@x.com", "errada-errada")).statusCode).toBe(401);
    }
    // 1 registro + 9 logins = 10 requisições; a 11ª estoura (limite compartilhado em /auth/*)
    const res = await login("ana@x.com", "errada-errada");
    expect(res.statusCode).toBe(429);
    expect(res.json().error.code).toBe("RATE_LIMITED");
  });
});

describe("/me", () => {
  it("sem token -> 401 UNAUTHORIZED", async () => {
    const res = await app.inject({ method: "GET", url: "/me" });
    expect(res.statusCode).toBe(401);
    expect(res.json().error.code).toBe("UNAUTHORIZED");
  });

  it("com token -> user", async () => {
    const { token } = (await reg()).json();
    const res = await app.inject({ method: "GET", url: "/me", headers: auth(token) });
    expect(res.statusCode).toBe(200);
    expect(res.json().user.email).toBe("ana@x.com");
  });

  it("token assinado com outro segredo -> 401", async () => {
    const other = await buildApp({ dbPath: ":memory:", jwtSecret: "outro-segredo" });
    const { token } = (
      await other.inject({ method: "POST", url: "/auth/register", payload: { name: "B", email: "b@x.com", password: "12345678" } })
    ).json();
    await other.close();
    await reg();
    const res = await app.inject({ method: "GET", url: "/me", headers: auth(token) });
    expect(res.statusCode).toBe(401);
  });

  it("token expirado (8 dias depois) -> 401", async () => {
    const { token } = (await reg()).json();
    vi.useFakeTimers({ toFake: ["Date"] });
    try {
      vi.setSystemTime(Date.now() + 8 * 24 * 3600 * 1000);
      const res = await app.inject({ method: "GET", url: "/me", headers: auth(token) });
      expect(res.statusCode).toBe(401);
      expect(res.json().error.code).toBe("UNAUTHORIZED");
    } finally {
      vi.useRealTimers();
    }
  });

  it("token de usuário que não existe mais -> 401", async () => {
    const token = app.jwt.sign({ sub: 9999 });
    const res = await app.inject({ method: "GET", url: "/me", headers: auth(token) });
    expect(res.statusCode).toBe(401);
  });

  it("lixo no Authorization -> 401", async () => {
    for (const h of ["Bearer", "Bearer abc.def.ghi", "Basic xxx", "xxx"]) {
      const res = await app.inject({ method: "GET", url: "/me", headers: { authorization: h } });
      expect(res.statusCode, h).toBe(401);
    }
  });

  it("o token vence em 7 dias", async () => {
    const { token } = (await reg()).json();
    const p = app.jwt.decode(token) as { iat: number; exp: number };
    expect(p.exp - p.iat).toBe(7 * 24 * 3600);
  });

  it("PATCH /me com trilha válida ok e inválida -> 400 UNKNOWN_TRACK", async () => {
    const { token } = (await reg()).json();
    const ok = await app.inject({ method: "PATCH", url: "/me", headers: auth(token), payload: { selectedTrackId: "tech" } });
    expect(ok.statusCode).toBe(200);
    expect(ok.json().user.selectedTrackId).toBe("tech");
    const bad = await app.inject({ method: "PATCH", url: "/me", headers: auth(token), payload: { selectedTrackId: "xyz" } });
    expect(bad.statusCode).toBe(400);
    expect(bad.json().error.code).toBe("UNKNOWN_TRACK");
    const me = await app.inject({ method: "GET", url: "/me", headers: auth(token) });
    expect(me.json().user.selectedTrackId).toBe("tech");
    const missing = await app.inject({ method: "PATCH", url: "/me", headers: auth(token), payload: {} });
    expect(missing.statusCode).toBe(400);
    expect(missing.json().error.code).toBe("VALIDATION_ERROR");
  });
});

describe("banco", () => {
  it("openDb é idempotente (migrações não rodam duas vezes) e liga foreign_keys", () => {
    const db = openDb(":memory:");
    expect(db.pragma("foreign_keys", { simple: true })).toBe(1);
    expect(db.prepare("SELECT COUNT(*) c FROM schema_version").get()).toEqual({ c: 4 });
    expect(() => db.prepare("INSERT INTO lesson_progress (user_id, lesson_id, best_stars, best_correct, attempts, last_attempt_at) VALUES (1,'x',1,1,1,'now')").run()).toThrow(/FOREIGN KEY/);
    expect(() => db.prepare("INSERT INTO users (name,email,password_hash,xp) VALUES ('a','a','h',-1)").run()).toThrow(/CHECK/);
    db.close();
  });

  it("migração v2 adiciona last_xp_at e funciona em banco v1 já existente (e é idempotente)", () => {
    const dir = mkdtempSync(path.join(tmpdir(), "ome-db-"));
    const file = path.join(dir, "old.db");
    // banco "antigo": só a v1, com dados
    const old = new Database(file);
    old.exec(
      "CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL UNIQUE COLLATE NOCASE, password_hash TEXT NOT NULL, xp INTEGER NOT NULL DEFAULT 0, streak INTEGER NOT NULL DEFAULT 0, last_active_date TEXT, selected_track_id TEXT, created_at TEXT NOT NULL DEFAULT (datetime('now')));" +
        "CREATE TABLE lesson_progress (user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, lesson_id TEXT NOT NULL, best_stars INTEGER NOT NULL, best_correct INTEGER NOT NULL, attempts INTEGER NOT NULL, last_attempt_at TEXT NOT NULL, PRIMARY KEY(user_id, lesson_id));" +
        "CREATE TABLE schema_version (version INTEGER NOT NULL); INSERT INTO schema_version VALUES (1);" +
        "INSERT INTO users (name,email,password_hash) VALUES ('a','a@x','h'); INSERT INTO lesson_progress VALUES (1,'basics-01',3,5,1,'now');",
    );
    old.close();
    for (let i = 0; i < 2; i++) {
      const db = openDb(file);
      const cols = (db.prepare("PRAGMA table_info(lesson_progress)").all() as { name: string }[]).map((c) => c.name);
      expect(cols).toContain("last_xp_at");
      expect(db.prepare("SELECT MAX(version) v FROM schema_version").get()).toEqual({ v: 4 });
      expect(db.prepare("SELECT best_stars, last_xp_at FROM lesson_progress").get()).toEqual({ best_stars: 3, last_xp_at: null });
      db.close();
    }
  });
});

describe("JWT endurecido", () => {
  const b64 = (o: unknown) => Buffer.from(JSON.stringify(o)).toString("base64url");
  function forge(header: object, payload: object, alg: "sha256" | "sha512" | null, secret = "test-secret"): string {
    const head = `${b64(header)}.${b64(payload)}`;
    if (!alg) return `${head}.`;
    return `${head}.${createHmac(alg, secret).update(head).digest("base64url")}`;
  }
  const claims = (over: object = {}) => ({
    sub: 1, iat: Math.floor(Date.now() / 1000), exp: Math.floor(Date.now() / 1000) + 600,
    iss: "ohmyenglish", aud: "ohmyenglish-app", ...over,
  });
  const me = (token: string) => app.inject({ method: "GET", url: "/me", headers: auth(token) });

  it("o token emitido traz iss e aud", async () => {
    const { token } = (await reg()).json();
    expect(app.jwt.decode(token)).toMatchObject({ iss: "ohmyenglish", aud: "ohmyenglish-app", sub: 1 });
  });

  it("token forjado com as claims certas e HS256 passa (controle do teste)", async () => {
    await reg();
    expect((await me(forge({ alg: "HS256", typ: "JWT" }, claims(), "sha256"))).statusCode).toBe(200);
  });

  it("iss errado, aud errado ou ausentes -> 401", async () => {
    await reg();
    const h = { alg: "HS256", typ: "JWT" };
    expect((await me(forge(h, claims({ iss: "outro" }), "sha256"))).statusCode).toBe(401);
    expect((await me(forge(h, claims({ aud: "outro" }), "sha256"))).statusCode).toBe(401);
    expect((await me(forge(h, claims({ iss: undefined, aud: undefined }), "sha256"))).statusCode).toBe(401);
  });

  it("token sem exp (eterno) -> 401", async () => {
    await reg();
    expect((await me(forge({ alg: "HS256", typ: "JWT" }, claims({ exp: undefined }), "sha256"))).statusCode).toBe(401);
  });

  it("algoritmo diferente de HS256 (HS512, none) -> 401", async () => {
    await reg();
    expect((await me(forge({ alg: "HS512", typ: "JWT" }, claims(), "sha512"))).statusCode).toBe(401);
    expect((await me(forge({ alg: "none", typ: "JWT" }, claims(), null))).statusCode).toBe(401);
  });

  it("senha com mais de 72 bytes UTF-8 -> 400; exatamente 72 bytes ok", async () => {
    const tooLong = "ç".repeat(37); // 74 bytes, 37 caracteres
    const r = await reg({ password: tooLong });
    expect(r.statusCode).toBe(400);
    expect(r.json().error.code).toBe("VALIDATION_ERROR");
    expect((await reg({ password: "a".repeat(73) })).statusCode).toBe(400);
    expect((await reg({ password: "a".repeat(72) })).statusCode).toBe(201);
  });
});
