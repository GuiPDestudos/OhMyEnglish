import { afterEach, beforeEach, describe, expect, it } from "vitest";
import type { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";
import { makeContentDir } from "./helpers.js";

let app: FastifyInstance;
let token: string;

beforeEach(async () => {
  app = await buildApp({ dbPath: ":memory:", jwtSecret: "t", contentDir: makeContentDir() });
  token = (
    await app.inject({ method: "POST", url: "/auth/register", payload: { name: "Ana", email: "ana@x.com", password: "senha-forte-1" } })
  ).json().token;
  app.db
    .prepare("INSERT INTO lesson_progress (user_id, lesson_id, best_stars, best_correct, attempts, last_attempt_at) VALUES (1, 't1-01', 1, 3, 1, 'now')")
    .run();
});
afterEach(async () => {
  await app.close();
});

const auth = () => ({ authorization: `Bearer ${token}` });
const get = (url: string) => app.inject({ method: "GET", url, headers: auth() });
const complete = (answers: Record<string, string>) =>
  app.inject({ method: "POST", url: "/lessons/t1-02/complete", headers: auth(), payload: { answers, tzOffsetMinutes: 0 } });
const five = (text: string) => Object.fromEntries([1, 2, 3, 4, 5].map((n) => [`t${n}`, text]));

describe("aula de conversação", () => {
  it("GET /lessons/:id entrega conversation, sem dialogue nem quiz", async () => {
    const { lesson } = (await get("/lessons/t1-02")).json();
    expect(lesson.kind).toBe("conversation");
    expect(lesson.conversation.turns).toHaveLength(5);
    expect(lesson).not.toHaveProperty("quiz");
    expect(lesson).not.toHaveProperty("dialogue");
  });

  it("aula sem kind no arquivo sai como standard", async () => {
    expect((await get("/lessons/t1-01")).json().lesson.kind).toBe("standard");
  });

  it('"I has a reservation" não conta ponto', async () => {
    const res = await complete({ ...five("I have a reservation"), t1: "I has a reservation" });
    expect(res.json().result).toMatchObject({ correct: 4, total: 5, stars: 2 });
  });

  it("tudo certo: 3 estrelas; vazio e chaves estranhas não pontuam; nada vai para a revisão", async () => {
    expect((await complete({ q1: "Yes, I do" })).json().result).toMatchObject({ correct: 0, total: 5, stars: 0 });
    expect((await complete(five("yeah I do"))).json().result).toMatchObject({ correct: 5, stars: 3, xpEarned: 65, unlockedLessonId: "t1-03" });
    expect((await get("/me/progress")).json().reviewCount).toBe(0);
  });
});

describe("unidades e desbloqueio", () => {
  it("GET /tracks/:id traz units, unit e kind; a 1ª de cada unidade está aberta", async () => {
    const b = (await get("/tracks/t1")).json();
    expect(b.units).toEqual([{ number: 1, title: "Um" }, { number: 2, title: "Dois" }]);
    expect(b.track).not.toHaveProperty("units");
    expect(b.lessons[1]).toMatchObject({ unit: 1, kind: "conversation" });
    expect(b.lessons[10]).toMatchObject({ id: "t1-11", unit: 2, kind: "standard", locked: false });
    expect(b.lessons[9].locked).toBe(true);
    expect(b.lessons[11].locked).toBe(true);
    expect((await get("/lessons/t1-11")).statusCode).toBe(200);
    expect((await get("/lessons/t1-12")).statusCode).toBe(403);
  });
});
