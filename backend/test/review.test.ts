import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";
import { makeContentDir } from "./helpers.js";

let app: FastifyInstance;
let token: string;

const register = async (email: string) =>
  (await app.inject({ method: "POST", url: "/auth/register", payload: { name: "Ana", email, password: "senha-forte-1" } })).json().token as string;

beforeEach(async () => {
  app = await buildApp({ dbPath: ":memory:", jwtSecret: "t", contentDir: makeContentDir() });
  token = await register("ana@x.com");
});
afterEach(async () => {
  vi.useRealTimers();
  await app.close();
});

const auth = (t = token) => ({ authorization: `Bearer ${t}` });
const get = async (url: string, t = token) => (await app.inject({ method: "GET", url, headers: auth(t) })).json();
const complete = (answers: Record<string, string>, tz = 0) =>
  app.inject({ method: "POST", url: "/lessons/t1-01/complete", headers: auth(), payload: { answers, tzOffsetMinutes: tz } });
const review = (answers: object[], tz = 0, t = token) =>
  app.inject({ method: "POST", url: "/me/review", headers: auth(t), payload: { answers, tzOffsetMinutes: tz } });

const right = (n: number) => ({ q1: "alpha1", q2: "bravo1", q3: "charlie1", q4: "delta1", q5: "echo1", ...(n ? { [`q${n}`]: "x" } : {}) });
const item = (vocabId: string, answer: string) => ({ lessonId: "t1-01", vocabId, answer });
const rows = () => app.db.prepare("SELECT user_id, vocab_id, box, due_at FROM review_items ORDER BY vocab_id").all();
const H = 3600_000;

describe("erros do quiz viram revisão", () => {
  it("erro grava box 0 vencendo já; acerto no quiz não grava", async () => {
    await complete(right(2));
    expect(rows()).toMatchObject([{ user_id: 1, vocab_id: "v2", box: 0 }]);
    const { items } = await get("/me/review");
    expect(items).toHaveLength(1);
    expect(items[0]).toMatchObject({ lessonId: "t1-01", vocabId: "v2", term: "bravo1", meaningPt: "significado 2", emoji: "🙂", imageQuery: "photo of bravo1", example: "Say bravo1 to me." });
    expect(items[0].options).toHaveLength(4);
    expect(new Set(items[0].options).size).toBe(4);
    expect(items[0].options).toContain("bravo1");
    for (const o of items[0].options) expect(o).toMatch(/1$/);
    expect((await get("/me/progress")).reviewCount).toBe(1);
  });

  it("a posição da opção certa varia", async () => {
    await complete(right(2));
    const positions = new Set<number>();
    for (let i = 0; i < 60; i++) positions.add((await get("/me/review")).items[0].options.indexOf("bravo1"));
    expect(positions.size).toBeGreaterThan(1);
  });

  it("errar de novo zera o item (box 0, vence já)", async () => {
    await complete(right(2));
    await review([item("v2", "bravo1")]);
    await complete(right(2));
    expect(rows()).toMatchObject([{ vocab_id: "v2", box: 0 }]);
    expect((await get("/me/progress")).reviewCount).toBe(1);
  });
});

describe("POST /me/review", () => {
  beforeEach(async () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-12-23T12:00:00Z"));
    await complete(right(2));
  });

  it("acerto: box 1 em 24h; segundo acerto remove; 3 XP por acerto", async () => {
    const before = (await get("/me/progress")).xp;
    const first = (await review([item("v2", "bravo1")])).json().result;
    expect(first).toEqual({ correct: 1, total: 1, xpEarned: 3, totalXp: before + 3, streak: 1, dailyXp: before + 3, dailyGoal: 100, remaining: 0 });
    expect(rows()).toMatchObject([{ box: 1, due_at: new Date(Date.now() + 24 * H).toISOString() }]);
    // ainda não venceu: não conta, não rende XP
    expect((await review([item("v2", "bravo1")])).json().result).toMatchObject({ total: 0, xpEarned: 0 });
    vi.setSystemTime(Date.now() + 25 * H);
    expect((await review([item("v2", "bravo1")])).json().result).toMatchObject({ correct: 1, xpEarned: 3, streak: 2, dailyXp: 3 });
    expect(rows()).toEqual([]);
  });

  it("erro volta para box 0 e não rende XP nem sequência", async () => {
    await review([item("v2", "bravo1")]);
    vi.setSystemTime(Date.now() + 25 * H);
    const r = (await review([item("v2", "alpha1")])).json().result;
    expect(r).toMatchObject({ correct: 0, total: 1, xpEarned: 0, remaining: 1 });
    expect(rows()).toMatchObject([{ box: 0, due_at: new Date().toISOString() }]);
  });

  it("repetidos contam uma vez; itens inexistentes são ignorados", async () => {
    const r = (await review([item("v2", "bravo1"), item("v2", "bravo1"), item("v3", "charlie1"), { lessonId: "nada", vocabId: "v1", answer: "x" }])).json().result;
    expect(r).toMatchObject({ correct: 1, total: 1, xpEarned: 3 });
  });

  it("mais de 10 respostas, corpo inválido e sem token", async () => {
    expect((await review(Array.from({ length: 11 }, () => item("v2", "x")))).statusCode).toBe(400);
    expect((await review([item("v2", "x".repeat(201))])).statusCode).toBe(400);
    expect((await review([item("v2", "x")], 9999)).statusCode).toBe(400);
    expect((await app.inject({ method: "GET", url: "/me/review" })).statusCode).toBe(401);
    expect((await app.inject({ method: "POST", url: "/me/review", payload: { answers: [], tzOffsetMinutes: 0 } })).statusCode).toBe(401);
  });

  it("revisão de outro usuário não vaza nem é alterada", async () => {
    const other = await register("b@x.com");
    expect((await get("/me/review", other)).items).toEqual([]);
    expect((await get("/me/progress", other)).reviewCount).toBe(0);
    expect((await review([item("v2", "bravo1")], 0, other)).json().result).toMatchObject({ total: 0, xpEarned: 0 });
    expect(rows()).toMatchObject([{ user_id: 1, box: 0 }]);
  });

  it("item órfão (aula ou palavra removida do conteúdo) é ignorado sem 500", async () => {
    const insert = app.db.prepare("INSERT INTO review_items (user_id, lesson_id, vocab_id, box, due_at) VALUES (1, ?, ?, 0, '2000-01-01T00:00:00.000Z')");
    insert.run("t1-99", "v1");
    insert.run("t1-01", "v99");
    const { items } = await get("/me/review");
    expect(items.map((i: { vocabId: string }) => i.vocabId)).toEqual(["v2"]);
    expect((await get("/me/progress")).reviewCount).toBe(1);
    const res = await review([{ lessonId: "t1-99", vocabId: "v1", answer: "x" }]);
    expect(res.statusCode).toBe(200);
    expect(res.json().result).toMatchObject({ total: 0, remaining: 1 });
  });

  it("GET devolve no máximo 10", async () => {
    const insert = app.db.prepare("INSERT INTO review_items (user_id, lesson_id, vocab_id, box, due_at) VALUES (1, ?, ?, 0, '2000-01-01T00:00:00.000Z')");
    for (const lesson of ["t1-03", "t1-04"]) for (let v = 1; v <= 6; v++) insert.run(lesson, `v${v}`);
    expect((await get("/me/review")).items).toHaveLength(10);
    expect((await get("/me/progress")).reviewCount).toBe(13);
  });

  it("21ª chamada no minuto -> 429", async () => {
    for (let i = 0; i < 20; i++) expect((await review([])).statusCode).toBe(200);
    expect((await review([])).statusCode).toBe(429);
  });
});

describe("meta diária", () => {
  it("o dia vira pelo fuso do aluno", async () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-12-23T02:50:00Z")); // 23h50 de 22/12 em UTC-3
    const first = (await complete(right(0), -180)).json().result;
    expect(first).toMatchObject({ dailyXp: 65, dailyGoal: 100 });
    expect((await get("/me/progress?tzOffsetMinutes=-180")).dailyXp).toBe(65);
    vi.setSystemTime(new Date("2026-12-23T03:10:00Z")); // 00h10 de 23/12
    expect((await get("/me/progress?tzOffsetMinutes=-180")).dailyXp).toBe(0);
    // 0 estrelas não soma, mas responde o dia atual
    expect((await complete({}, -180)).json().result.dailyXp).toBe(0);
  });

  it("soma no mesmo dia e recomeça no seguinte", async () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-12-23T12:00:00Z"));
    await complete(right(2));
    const total = (await get("/me/progress")).dailyXp;
    expect((await review([item("v2", "bravo1")])).json().result.dailyXp).toBe(total + 3);
    vi.setSystemTime(new Date("2026-12-24T12:00:00Z"));
    expect((await complete(right(0))).json().result.dailyXp).toBe(13);
  });

  it("PATCH /me muda a meta; valores fora de 50/100/200 e corpo vazio -> 400", async () => {
    const patch = (payload: object) => app.inject({ method: "PATCH", url: "/me", headers: auth(), payload });
    expect((await get("/me")).user.dailyGoal).toBe(100);
    expect((await patch({ dailyGoal: 200 })).json().user).toMatchObject({ dailyGoal: 200, selectedTrackId: null });
    expect((await get("/me/progress")).dailyGoal).toBe(200);
    for (const payload of [{ dailyGoal: 75 }, { dailyGoal: "50" }, {}]) expect((await patch(payload)).statusCode).toBe(400);
    // trilha inválida não grava a meta pela metade
    expect((await patch({ dailyGoal: 50, selectedTrackId: "xyz" })).statusCode).toBe(400);
    expect((await get("/me")).user.dailyGoal).toBe(200);
    expect((await patch({ dailyGoal: 50, selectedTrackId: "t1" })).json().user).toMatchObject({ dailyGoal: 50, selectedTrackId: "t1" });
  });
});
