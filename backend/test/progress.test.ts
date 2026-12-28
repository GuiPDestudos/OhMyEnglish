import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";

let app: FastifyInstance;
let token: string;

beforeEach(async () => {
  app = await buildApp({ dbPath: ":memory:", jwtSecret: "t" });
  token = (
    await app.inject({ method: "POST", url: "/auth/register", payload: { name: "Ana", email: "ana@x.com", password: "senha-forte-1" } })
  ).json().token;
});
afterEach(async () => {
  vi.useRealTimers();
  await app.close();
});

const total = (trackId: string) => app.content.lessonsByTrack.get(trackId)!.length;
const auth = (t = token) => ({ authorization: `Bearer ${t}` });

function standard(lessonId: string) {
  const lesson = app.content.lessons.get(lessonId)!;
  if (lesson.kind !== "standard") throw new Error(`${lessonId} não é standard`);
  return lesson;
}

/** Respostas certas com `wrong` questões erradas no fim. */
function answersFor(lessonId: string, wrong = 0): Record<string, string> {
  const lesson = standard(lessonId);
  const out: Record<string, string> = {};
  lesson.quiz.forEach((q, i) => {
    out[q.id] = i >= lesson.quiz.length - wrong ? "__errado__" : q.answer;
  });
  return out;
}

const complete = (lessonId: string, answers: Record<string, string>, tz = 0, t = token) =>
  app.inject({
    method: "POST",
    url: `/lessons/${lessonId}/complete`,
    headers: auth(t),
    payload: { answers, tzOffsetMinutes: tz },
  });

describe("POST /lessons/:id/complete", () => {
  it("tudo certo em basics-01: 3 estrelas, 65 XP, streak 1, libera basics-02", async () => {
    const res = await complete("basics-01", answersFor("basics-01"));
    expect(res.statusCode).toBe(200);
    expect(res.json().result).toEqual({
      correct: 5, total: 5, stars: 3, xpEarned: 65, totalXp: 65, streak: 1, unlockedLessonId: "basics-02", dailyXp: 65, dailyGoal: 100,
    });
  });

  it("repetir logo em seguida: 0 XP, não libera de novo, XP não muda", async () => {
    await complete("basics-01", answersFor("basics-01"));
    const res = await complete("basics-01", answersFor("basics-01"));
    expect(res.json().result).toMatchObject({ xpEarned: 0, totalXp: 65, unlockedLessonId: null, streak: 1 });
  });

  it("repetir com a última concessão de XP há 21h: 13 XP; há 19h: 0", async () => {
    await complete("basics-01", answersFor("basics-01"));
    const ago = (h: number) => new Date(Date.now() - h * 3600_000).toISOString();
    const setXpAt = (iso: string) =>
      app.db.prepare("UPDATE lesson_progress SET last_xp_at = ? WHERE lesson_id = 'basics-01'").run(iso);
    setXpAt(ago(19));
    expect((await complete("basics-01", answersFor("basics-01"))).json().result.xpEarned).toBe(0);
    setXpAt(ago(21));
    const res = await complete("basics-01", answersFor("basics-01"));
    expect(res.json().result).toMatchObject({ xpEarned: 13, totalXp: 78 });
    // a concessão renovou o relógio: repetir de novo rende 0
    expect((await complete("basics-01", answersFor("basics-01"))).json().result.xpEarned).toBe(0);
  });

  it("linha antiga sem last_xp_at (NULL) é elegível à repetição", async () => {
    await complete("basics-01", answersFor("basics-01"));
    app.db.prepare("UPDATE lesson_progress SET last_xp_at = NULL").run();
    expect((await complete("basics-01", answersFor("basics-01"))).json().result.xpEarned).toBe(13);
  });

  it("tentativa pior não reduz bestStars", async () => {
    await complete("basics-01", answersFor("basics-01"));
    const worse = await complete("basics-01", answersFor("basics-01", 2)); // 3/5 = 1 estrela
    expect(worse.json().result.stars).toBe(1);
    const track = await app.inject({ method: "GET", url: "/tracks/basics", headers: auth() });
    expect(track.json().lessons[0].bestStars).toBe(3);
    const row = app.db.prepare("SELECT best_stars, best_correct, attempts FROM lesson_progress WHERE lesson_id='basics-01'").get();
    expect(row).toEqual({ best_stars: 3, best_correct: 5, attempts: 2 });
  });

  it("0 estrelas: xp 0, streak inalterado, próxima continua bloqueada", async () => {
    const res = await complete("basics-01", answersFor("basics-01", 5));
    expect(res.json().result).toMatchObject({ correct: 0, stars: 0, xpEarned: 0, totalXp: 0, streak: 0, unlockedLessonId: null });
    const track = await app.inject({ method: "GET", url: "/tracks/basics", headers: auth() });
    expect(track.json().lessons[1].locked).toBe(true);
    expect((await app.inject({ method: "GET", url: "/lessons/basics-02", headers: auth() })).statusCode).toBe(403);
  });

  it("depois de 0 estrelas, passar com 1 estrela conta como primeira conclusão", async () => {
    await complete("basics-01", answersFor("basics-01", 5));
    const res = await complete("basics-01", answersFor("basics-01", 2)); // 3 certas = 1 estrela
    expect(res.json().result).toMatchObject({ stars: 1, xpEarned: 35, unlockedLessonId: "basics-02" });
  });

  it("lição bloqueada -> 403 LESSON_LOCKED; inexistente -> 404", async () => {
    const res = await complete("basics-02", answersFor("basics-02"));
    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe("LESSON_LOCKED");
    expect((await complete("nada", {})).statusCode).toBe(404);
  });

  it("tzOffsetMinutes fora da faixa -> 400; não inteiro -> 400", async () => {
    expect((await complete("basics-01", {}, 9999)).statusCode).toBe(400);
    expect((await complete("basics-01", {}, -721)).statusCode).toBe(400);
    expect((await complete("basics-01", {}, 840)).statusCode).toBe(200);
    expect((await complete("basics-01", {}, 1.5)).statusCode).toBe(400);
  });

  it("answers com mais de 50 chaves -> 400; sem answers -> 400", async () => {
    const many = Object.fromEntries(Array.from({ length: 51 }, (_, i) => [`k${i}`, "x"]));
    expect((await complete("basics-01", many)).statusCode).toBe(400);
    const res = await app.inject({ method: "POST", url: "/lessons/basics-01/complete", headers: auth(), payload: { tzOffsetMinutes: 0 } });
    expect(res.statusCode).toBe(400);
  });

  it("respostas a questões inexistentes são ignoradas e questão sem resposta conta errada", async () => {
    const lesson = standard("basics-01");
    const answers: Record<string, string> = { q99: "hey", __proto__x: "y" };
    for (const q of lesson.quiz.slice(0, 4)) answers[q.id] = q.answer; // q5 sem resposta
    const res = await complete("basics-01", answers);
    expect(res.json().result).toMatchObject({ correct: 4, total: 5, stars: 2 });
  });

  it("chave '__proto__' / 'constructor' nas respostas não quebra nada", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/lessons/basics-01/complete",
      headers: { ...auth(), "content-type": "application/json" },
      payload: '{"answers":{"__proto__":"x","constructor":"y","toString":"z"},"tzOffsetMinutes":0}',
    });
    expect([200, 400]).toContain(res.statusCode);
    if (res.statusCode === 200) expect(res.json().result.correct).toBe(0);
  });

  it("resposta correta no id errado de questão não pontua", async () => {
    const lesson = standard("basics-01");
    const answers = Object.fromEntries(lesson.quiz.map((q) => [q.id, lesson.quiz[0]!.answer]));
    const res = await complete("basics-01", answers);
    expect(res.json().result.correct).toBeLessThanOrEqual(2);
  });

  it("exige token", async () => {
    const res = await app.inject({ method: "POST", url: "/lessons/basics-01/complete", payload: { answers: {}, tzOffsetMinutes: 0 } });
    expect(res.statusCode).toBe(401);
  });
});

describe("sequência (streak) pelo dia local", () => {
  it("23h50 e 00h10 locais (UTC-3) são dias consecutivos: streak 2", async () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-12-23T02:50:00Z")); // 23h50 de 22/12 no Brasil
    expect((await complete("basics-01", answersFor("basics-01"), -180)).json().result.streak).toBe(1);
    vi.setSystemTime(new Date("2026-12-23T03:10:00Z")); // 00h10 de 23/12
    expect((await complete("basics-01", answersFor("basics-01"), -180)).json().result.streak).toBe(2);
  });

  it("duas aulas no mesmo dia local não somam", async () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-12-23T12:00:00Z"));
    await complete("basics-01", answersFor("basics-01"), -180);
    vi.setSystemTime(new Date("2026-12-23T20:00:00Z"));
    expect((await complete("basics-01", answersFor("basics-01"), -180)).json().result.streak).toBe(1);
  });

  it("pular um dia reinicia em 1", async () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-12-20T12:00:00Z"));
    await complete("basics-01", answersFor("basics-01"));
    vi.setSystemTime(new Date("2026-12-23T12:00:00Z"));
    expect((await complete("basics-01", answersFor("basics-01"))).json().result.streak).toBe(1);
  });

  it("tentativa com 0 estrelas não conta nem quebra a sequência", async () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-12-22T12:00:00Z"));
    await complete("basics-01", answersFor("basics-01"));
    vi.setSystemTime(new Date("2026-12-23T12:00:00Z"));
    const zero = await complete("basics-01", answersFor("basics-01", 5));
    expect(zero.json().result.streak).toBe(1);
    vi.setSystemTime(new Date("2026-12-23T13:00:00Z"));
    expect((await complete("basics-01", answersFor("basics-01"))).json().result.streak).toBe(2);
  });
});

describe("GET /me/progress", () => {
  it("zerado: 5 trilhas", async () => {
    const res = await app.inject({ method: "GET", url: "/me/progress", headers: auth() });
    expect(res.statusCode).toBe(200);
    const b = res.json();
    expect(b).toMatchObject({ xp: 0, streak: 0, lessonsCompleted: 0 });
    expect(b.tracks).toHaveLength(5);
    expect(b.tracks[0]).toEqual({ trackId: "basics", completed: 0, total: total("basics") });
  });

  it("reflete xp, lessonsCompleted (bestStars>=1) e progresso por trilha", async () => {
    await complete("basics-01", answersFor("basics-01"));
    await complete("tech-01", answersFor("tech-01", 5)); // 0 estrelas: não conta
    const b = (await app.inject({ method: "GET", url: "/me/progress", headers: auth() })).json();
    expect(b.xp).toBe(65);
    expect(b.streak).toBe(1);
    expect(b.lessonsCompleted).toBe(1);
    expect(b.tracks.find((t: { trackId: string }) => t.trackId === "basics")).toEqual({ trackId: "basics", completed: 1, total: total("basics") });
    expect(b.tracks.find((t: { trackId: string }) => t.trackId === "tech")).toEqual({ trackId: "tech", completed: 0, total: total("tech") });
  });

  it("e GET /me mostra o mesmo xp/streak", async () => {
    await complete("basics-01", answersFor("basics-01"));
    const me = (await app.inject({ method: "GET", url: "/me", headers: auth() })).json().user;
    expect(me).toMatchObject({ xp: 65, streak: 1 });
  });

  it("progresso é isolado por usuário", async () => {
    await complete("basics-01", answersFor("basics-01"));
    const other = (
      await app.inject({ method: "POST", url: "/auth/register", payload: { name: "B", email: "b@x.com", password: "12345678" } })
    ).json().token;
    const b = (await app.inject({ method: "GET", url: "/me/progress", headers: auth(other) })).json();
    expect(b).toMatchObject({ xp: 0, lessonsCompleted: 0 });
  });
});

describe("sequência efetiva na leitura", () => {
  const setLast = (d: string) =>
    app.db.prepare("UPDATE users SET streak = 4, last_active_date = ? WHERE id = 1").run(d);
  const iso = (offsetDays: number) => new Date(Date.now() + offsetDays * 86400000).toISOString().slice(0, 10);

  it("/me/progress e /me zeram quando a última atividade foi há 2+ dias, sem escrever no banco", async () => {
    setLast(iso(-3));
    const p = await app.inject({ method: "GET", url: "/me/progress", headers: auth() });
    expect(p.json().streak).toBe(0);
    const m = await app.inject({ method: "GET", url: "/me", headers: auth() });
    expect(m.json().user.streak).toBe(0);
    expect(app.db.prepare("SELECT streak FROM users WHERE id = 1").get()).toEqual({ streak: 4 });
  });

  it("mantém quando foi ontem ou hoje", async () => {
    setLast(iso(-1));
    expect((await app.inject({ method: "GET", url: "/me/progress", headers: auth() })).json().streak).toBe(4);
    setLast(iso(0));
    expect((await app.inject({ method: "GET", url: "/me", headers: auth() })).json().user.streak).toBe(4);
  });

  it("valida a faixa de tzOffsetMinutes", async () => {
    for (const url of ["/me?tzOffsetMinutes=9999", "/me/progress?tzOffsetMinutes=9999", "/me?tzOffsetMinutes=abc", "/me/progress?tzOffsetMinutes=-721"]) {
      const r = await app.inject({ method: "GET", url, headers: auth() });
      expect(r.statusCode, url).toBe(400);
      expect(r.json().error.code).toBe("VALIDATION_ERROR");
    }
    expect((await app.inject({ method: "GET", url: "/me?tzOffsetMinutes=-180", headers: auth() })).statusCode).toBe(200);
  });
});

describe("limite de taxa em /complete", () => {
  it("21ª conclusão no minuto -> 429; outro usuário segue livre", async () => {
    for (let i = 0; i < 20; i++) expect((await complete("basics-01", {})).statusCode).toBe(200);
    const over = await complete("basics-01", {});
    expect(over.statusCode).toBe(429);
    expect(over.json().error.code).toBe("RATE_LIMITED");
    const other = (
      await app.inject({ method: "POST", url: "/auth/register", payload: { name: "B", email: "b@x.com", password: "12345678" } })
    ).json().token;
    expect((await complete("basics-01", {}, 0, other)).statusCode).toBe(200);
  });
});
