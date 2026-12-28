import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { FastifyInstance } from "fastify";
import { buildApp, type BuildAppOptions } from "../src/app.js";
import { openDb } from "../src/db.js";
import { fallbackQuery } from "../src/images/fallback.js";
import { OutboundQueue, QueueTimeoutError } from "../src/images/queue.js";
import { retryAfterMs } from "../src/images/retry.js";
import { ImageStore } from "../src/images/store.js";

const DAY = 24 * 3600 * 1000;
const IMG = { url: "https://upload.wikimedia.org/a.jpg", thumbUrl: "https://upload.wikimedia.org/t.jpg", title: "a", author: "", license: "" };

const found = () =>
  new Response(JSON.stringify({ query: { pages: { a: { title: "File:A.jpg", index: 1, imageinfo: [{ url: IMG.url }] } } } }));
const empty = () => new Response(JSON.stringify({ batchcomplete: "" }));
const status = (code: number, retryAfter?: string) =>
  new Response("no", { status: code, headers: retryAfter === undefined ? {} : { "retry-after": retryAfter } });

const apps: FastifyInstance[] = [];
afterEach(async () => {
  vi.useRealTimers();
  for (const a of apps.splice(0)) await a.close();
});

/** App com relógio falso (`clock.t`), sem intervalo entre chamadas e Wikimedia simulado. */
async function setup(impl: (q: string) => Response | Promise<Response>, over: Partial<BuildAppOptions> = {}) {
  const clock = { t: Date.parse("2026-12-28T12:00:00Z") };
  const queries: string[] = [];
  const app = await buildApp({
    dbPath: ":memory:",
    jwtSecret: "t",
    fetchImpl: (async (u: string) => {
      const q = new URL(u).searchParams.get("gsrsearch")!.replace("filetype:bitmap ", "");
      queries.push(q);
      return impl(q);
    }) as unknown as typeof fetch,
    images: { now: () => clock.t, minIntervalMs: 0 },
    ...over,
  });
  apps.push(app);
  const email = `${apps.length}-${Math.random()}@x.com`;
  const token = (
    await app.inject({ method: "POST", url: "/auth/register", payload: { name: "Ana", email, password: "senha-forte-1" } })
  ).json().token as string;
  const get = async (q: string) => {
    const r = await app.inject({ method: "GET", url: `/images?q=${encodeURIComponent(q)}`, headers: { authorization: `Bearer ${token}` } });
    expect(r.statusCode).toBe(200);
    return { images: r.json().images as unknown[], cache: r.headers["cache-control"] };
  };
  return { app, clock, queries, get };
}

describe("cache persistente", () => {
  const file = () => path.join(mkdtempSync(path.join(tmpdir(), "ome-img-")), "a.db");

  it("sobrevive a reabrir o app no mesmo banco", async () => {
    const dbPath = file();
    const first = await setup(() => found(), { dbPath });
    expect((await first.get("Coffee")).images).toHaveLength(1);
    await apps.pop()!.close();
    const second = await setup(() => found(), { dbPath });
    const r = await second.get("coffee");
    expect(r).toEqual({ images: [expect.objectContaining({ url: IMG.url })], cache: "private, max-age=86400" });
    expect(second.queries).toEqual([]);
  });

  it("achados valem 30 dias", async () => {
    const s = await setup(() => found());
    await s.get("coffee");
    s.clock.t += 30 * DAY - 1000;
    await s.get("coffee");
    expect(s.queries).toHaveLength(1);
    s.clock.t += 2000;
    await s.get("coffee");
    expect(s.queries).toHaveLength(2);
  });

  it("vazios valem 1 dia (e respondem no-store)", async () => {
    const s = await setup(() => empty());
    expect((await s.get("zzzz")).cache).toBe("no-store");
    s.clock.t += DAY - 1000;
    expect((await s.get("zzzz")).cache).toBe("no-store");
    expect(s.queries).toHaveLength(1);
    s.clock.t += 2000;
    await s.get("zzzz");
    expect(s.queries).toHaveLength(2);
  });

  it.each(["{não é json", '{"a":1}', '[{"url":5}]'])("linha corrompida (%s) é tratada como ausente", async (raw) => {
    const s = await setup(() => found());
    s.app.db.prepare("INSERT INTO image_cache VALUES ('coffee', ?, '2999-01-01T00:00:00.000Z')").run(raw);
    expect((await s.get("coffee")).images).toHaveLength(1);
    expect(s.queries).toHaveLength(1);
  });

  it("limite de linhas: apaga as que vencem antes", () => {
    const db = openDb(":memory:");
    const store = new ImageStore(db, () => 0, 3);
    for (const [q, ttl] of [["a", 5], ["b", 1], ["c", 4], ["d", 3], ["e", 2]] as const) store.set(q, [], ttl * DAY);
    expect(db.prepare("SELECT query FROM image_cache ORDER BY query").all()).toEqual([{ query: "a" }, { query: "c" }, { query: "d" }]);
    expect(store.get("a")).toEqual({ images: [], ttlMs: 5 * DAY });
    db.close();
  });

  it("o limite padrão é 5000", () => {
    const db = openDb(":memory:");
    const store = new ImageStore(db);
    db.transaction(() => {
      for (let i = 0; i < 5003; i++) store.set(`q${i}`, [], DAY + i);
    })();
    expect(db.prepare("SELECT COUNT(*) c FROM image_cache").get()).toEqual({ c: 5000 });
    db.close();
  });
});

describe("fila de saída", () => {
  it("uma chamada por vez, com 250 ms entre inícios", async () => {
    vi.useFakeTimers();
    vi.setSystemTime(0);
    const queue = new OutboundQueue();
    const starts: number[] = [];
    let running = 0;
    let max = 0;
    const task = (ms: number) => async () => {
      starts.push(Date.now());
      max = Math.max(max, ++running);
      await new Promise((r) => setTimeout(r, ms));
      running--;
    };
    const all = Promise.all([queue.run(task(10)), queue.run(task(400)), queue.run(task(0))]);
    await vi.advanceTimersByTimeAsync(2000);
    await all;
    expect(starts).toEqual([0, 250, 650]);
    expect(max).toBe(1);
  });

  it("quem espera mais de 8 s desiste sem ser executado; a fila segue", async () => {
    vi.useFakeTimers();
    const queue = new OutboundQueue();
    let release!: () => void;
    const first = queue.run(() => new Promise<void>((r) => (release = r)));
    const task = vi.fn(async () => "b");
    const second = queue.run(task);
    const rejected = expect(second).rejects.toBeInstanceOf(QueueTimeoutError);
    await vi.advanceTimersByTimeAsync(8001);
    await rejected;
    release();
    await first;
    const third = queue.run(async () => "c");
    await vi.advanceTimersByTimeAsync(300);
    expect(await third).toBe("c");
    expect(task).not.toHaveBeenCalled();
  });

  it("a falha de uma tarefa não trava a fila", async () => {
    const queue = new OutboundQueue({ minIntervalMs: 0 });
    await expect(queue.run(async () => Promise.reject(new Error("x")))).rejects.toThrow("x");
    expect(await queue.run(async () => 1)).toBe(1);
  });

  it("na API: espera estourada responde vazio no-store e não cacheia", async () => {
    let release!: () => void;
    const gate = new Promise<void>((r) => (release = r));
    const s = await setup(async (q) => {
      if (q === "slow") await gate;
      return found();
    }, { images: { minIntervalMs: 0, maxWaitMs: 30 } });
    const slow = s.get("slow");
    await vi.waitFor(() => expect(s.queries).toEqual(["slow"]));
    expect(await s.get("tea")).toEqual({ images: [], cache: "no-store" });
    release();
    await slow;
    expect((await s.get("tea")).images).toHaveLength(1);
    expect(s.queries).toEqual(["slow", "tea"]);
  });
});

describe("429 e 503", () => {
  it("retryAfterMs: segundos, data HTTP, padrão e teto", () => {
    const now = Date.parse("2026-12-28T12:00:00Z");
    expect(retryAfterMs("5", now)).toBe(5000);
    expect(retryAfterMs("Mon, 28 Dec 2026 12:02:00 GMT", now)).toBe(120_000);
    expect(retryAfterMs(null, now)).toBe(60_000);
    expect(retryAfterMs("logo mais", now)).toBe(60_000);
    expect(retryAfterMs("-5", now)).toBe(60_000);
    expect(retryAfterMs("99999", now)).toBe(600_000);
    expect(retryAfterMs("Mon, 28 Dec 2026 11:00:00 GMT", now)).toBe(0);
  });

  it.each([429, 503])("%i pausa as chamadas pelo Retry-After, sem cachear", async (code) => {
    let limited = true;
    const s = await setup(() => (limited ? status(code, "30") : found()));
    expect(await s.get("coffee")).toEqual({ images: [], cache: "no-store" });
    limited = false;
    s.clock.t += 29_000;
    expect(await s.get("coffee")).toEqual({ images: [], cache: "no-store" });
    expect(await s.get("tea")).toEqual({ images: [], cache: "no-store" });
    expect(s.queries).toHaveLength(1);
    s.clock.t += 1000;
    expect((await s.get("coffee")).images).toHaveLength(1);
    expect(s.queries).toHaveLength(2);
  });

  it.each(["cirrussearch-too-busy-error", "ratelimited", "maxlag"])("erro %s dentro de um 200 pausa 15 s, sem cachear", async (code) => {
    let busy = true;
    const s = await setup(() => (busy ? new Response(JSON.stringify({ error: { code } })) : found()));
    expect(await s.get("coffee")).toEqual({ images: [], cache: "no-store" });
    busy = false;
    s.clock.t += 14_000;
    await s.get("coffee");
    expect(s.queries).toHaveLength(1);
    s.clock.t += 1000;
    expect((await s.get("coffee")).images).toHaveLength(1);
  });

  it("sem Retry-After pausa 60 s; o cache continua servindo durante a pausa", async () => {
    let limited = false;
    const s = await setup(() => (limited ? status(429) : found()));
    await s.get("coffee");
    limited = true;
    await s.get("tea");
    expect((await s.get("coffee")).images).toHaveLength(1);
    s.clock.t += 59_000;
    await s.get("milk");
    expect(s.queries).toEqual(["coffee", "tea"]);
    limited = false;
    s.clock.t += 1000;
    expect((await s.get("milk")).images).toHaveLength(1);
  });

  it("quem já estava na fila não chama o Wikimedia depois do 429", async () => {
    let release!: () => void;
    const gate = new Promise<void>((r) => (release = r));
    const s = await setup(async () => {
      await gate;
      return status(429, "30");
    });
    const all = [s.get("coffee"), s.get("tea")];
    await new Promise((r) => setTimeout(r, 50));
    release();
    for (const r of await Promise.all(all)) expect(r).toEqual({ images: [], cache: "no-store" });
    expect(s.queries).toHaveLength(1);
  });
});

describe("busca de reserva", () => {
  it.each([
    ["two friends waving hello", "two hello"],
    ["a person holding an umbrella in the rain", "umbrella rain"],
    ["my friend's dog running on the beach", "dog beach"],
    ["people in the morning", "morning"],
    ["glass of iced coffee on a table", "glass iced"],
    ["coffee", undefined],
    ["coffee cup", undefined],
    ["someone waving", undefined],
    ["the man with a hat", "hat"],
  ])("%s -> %s", (q, expected) => {
    expect(fallbackQuery(q)).toBe(expected);
  });

  it("vazio: tenta uma vez com as palavras principais e cacheia pela consulta original", async () => {
    const s = await setup((q) => (q === "dog beach" ? found() : empty()));
    expect((await s.get("a dog running on the beach")).images).toHaveLength(1);
    expect((await s.get("a dog running on the beach")).images).toHaveLength(1);
    expect(s.queries).toEqual(["a dog running on the beach", "dog beach"]);
  });

  it("reserva também vazia: cacheia o vazio e não tenta de novo", async () => {
    const s = await setup(() => empty());
    await s.get("a dog on the beach");
    await s.get("a dog on the beach");
    expect(s.queries).toEqual(["a dog on the beach", "dog beach"]);
  });

  it("erro na busca completa não dispara a reserva; erro na reserva não cacheia", async () => {
    let failOn = "a dog on the beach";
    const s = await setup((q) => (q === failOn ? status(500) : empty()));
    await s.get("a dog on the beach");
    expect(s.queries).toHaveLength(1);
    failOn = "dog beach";
    await s.get("a dog on the beach");
    await s.get("a dog on the beach");
    expect(s.queries).toHaveLength(5);
  });
});
