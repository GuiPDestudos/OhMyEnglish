import { afterEach, beforeEach, describe, expect, it } from "vitest";
import type { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";
import { loadContent } from "../src/content/loader.js";
import { isUnlocked } from "../src/lessons/unlock.js";

let app: FastifyInstance;
let token: string;
let userId: number;

beforeEach(async () => {
  app = await buildApp({ dbPath: ":memory:", jwtSecret: "t" });
  const res = await app.inject({
    method: "POST",
    url: "/auth/register",
    payload: { name: "Ana", email: "ana@x.com", password: "senha-forte-1" },
  });
  token = res.json().token;
  userId = res.json().user.id;
});
afterEach(async () => {
  await app.close();
});

const get = (url: string, t: string | null = token) =>
  app.inject({ method: "GET", url, headers: t ? { authorization: `Bearer ${t}` } : {} });

describe("GET /tracks", () => {
  it("5 trilhas com o lessonCount do conteúdo", async () => {
    const res = await get("/tracks");
    expect(res.statusCode).toBe(200);
    const { tracks } = res.json();
    expect(tracks).toHaveLength(5);
    for (const t of tracks) {
      expect(t.lessonCount).toBe(app.content.lessonsByTrack.get(t.id)!.length);
      expect(Object.keys(t).sort()).toEqual(["color", "description", "emoji", "id", "lessonCount", "title"]);
    }
  });
  it("exige token", async () => {
    expect((await get("/tracks", null)).statusCode).toBe(401);
  });
});

describe("GET /tracks/:trackId", () => {
  it("tech-01 livre, tech-02 bloqueada, bestStars 0", async () => {
    const res = await get("/tracks/tech");
    expect(res.statusCode).toBe(200);
    const b = res.json();
    expect(b.track.id).toBe("tech");
    expect(b.units[0]).toEqual({ number: 1, title: "No time" });
    expect(b.lessons.slice(0, 2)).toEqual([
      { id: "tech-01", title: "Daily standup", order: 1, level: 1, locked: false, bestStars: 0, unit: 1, kind: "standard" },
      { id: "tech-02", title: "Debugging with a teammate", order: 2, level: 2, locked: true, bestStars: 0, unit: 1, kind: "standard" },
    ]);
  });
  it("trilha inexistente -> 404 NOT_FOUND", async () => {
    const res = await get("/tracks/nada");
    expect(res.statusCode).toBe(404);
    expect(res.json().error.code).toBe("NOT_FOUND");
  });
  it("progresso de outro usuário não vaza", async () => {
    app.db
      .prepare("INSERT INTO lesson_progress (user_id, lesson_id, best_stars, best_correct, attempts, last_attempt_at) VALUES (?, 'tech-01', 3, 5, 1, 'now')")
      .run(userId);
    const other = (
      await app.inject({ method: "POST", url: "/auth/register", payload: { name: "B", email: "b@x.com", password: "12345678" } })
    ).json().token;
    expect((await get("/tracks/tech", other)).json().lessons[1].locked).toBe(true);
    expect((await get("/tracks/tech")).json().lessons[1].locked).toBe(false);
  });
});

describe("GET /lessons/:lessonId", () => {
  it("lição bloqueada -> 403 LESSON_LOCKED", async () => {
    const res = await get("/lessons/tech-02");
    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe("LESSON_LOCKED");
  });
  it("inexistente -> 404", async () => {
    expect((await get("/lessons/nada")).statusCode).toBe(404);
  });
  it("basics-01 entrega a lição completa com answer e correct", async () => {
    const res = await get("/lessons/basics-01");
    expect(res.statusCode).toBe(200);
    const { lesson } = res.json();
    expect(lesson.id).toBe("basics-01");
    expect(lesson.vocab).toHaveLength(6);
    expect(lesson.quiz).toHaveLength(5);
    expect(lesson.quiz[0].answer).toBeTypeOf("string");
    expect(lesson.dialogue.nodes[0].choices.some((c: { correct: boolean }) => c.correct)).toBe(true);
    expect(lesson.dialogue.startNodeId).toBe("n1");
  });
  it("com 1 estrela na anterior, a seguinte abre", async () => {
    app.db.prepare("INSERT INTO lesson_progress (user_id, lesson_id, best_stars, best_correct, attempts, last_attempt_at) VALUES (?, 'tech-01', 1, 3, 1, 'now')").run(userId);
    expect((await get("/lessons/tech-02")).statusCode).toBe(200);
  });
  it("0 estrelas na anterior não abre", async () => {
    app.db.prepare("INSERT INTO lesson_progress (user_id, lesson_id, best_stars, best_correct, attempts, last_attempt_at) VALUES (?, 'tech-01', 0, 1, 1, 'now')").run(userId);
    expect((await get("/lessons/tech-02")).statusCode).toBe(403);
  });
});

describe("isUnlocked", () => {
  const content = loadContent();
  const l = (id: string) => content.lessons.get(id)!;
  it("order 1 sempre livre", () => {
    expect(isUnlocked(l("work-01"), new Map(), content)).toBe(true);
  });
  it("order 2 depende das estrelas da anterior (mesma trilha)", () => {
    expect(isUnlocked(l("work-02"), new Map(), content)).toBe(false);
    expect(isUnlocked(l("work-02"), new Map([["work-01", 0]]), content)).toBe(false);
    expect(isUnlocked(l("work-02"), new Map([["work-01", 1]]), content)).toBe(true);
    expect(isUnlocked(l("work-02"), new Map([["tech-01", 3]]), content)).toBe(false);
  });
});
