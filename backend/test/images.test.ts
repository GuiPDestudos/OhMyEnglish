import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";
import { TtlCache } from "../src/images/cache.js";
import { searchWikimedia, USER_AGENT } from "../src/images/wikimedia.js";

const SAMPLE = {
  batchcomplete: "",
  query: {
    pages: {
      "222": {
        pageid: 222, ns: 6, title: "File:Logo_coffee.svg", index: 1,
        imageinfo: [{ url: "https://upload.wikimedia.org/a/Logo_coffee.svg", thumburl: "https://upload.wikimedia.org/t/640px-Logo_coffee.svg.png",
          extmetadata: { Artist: { value: "Someone" }, LicenseShortName: { value: "CC0" } } }],
      },
      "111": {
        pageid: 111, ns: 6, title: "File:Cup_of_coffee.jpg", index: 2,
        imageinfo: [{ url: "https://upload.wikimedia.org/a/Cup_of_coffee.jpg", thumburl: "https://upload.wikimedia.org/t/640px-Cup_of_coffee.jpg",
          extmetadata: { Artist: { value: '<a href="//commons.wikimedia.org/wiki/User:Jo">Jo &amp; Co</a>' }, LicenseShortName: { value: "CC BY-SA 4.0" } } }],
      },
      "333": {
        pageid: 333, ns: 6, title: "File:Beans.PNG", index: 3,
        imageinfo: [{ url: "https://upload.wikimedia.org/a/Beans.PNG", thumburl: "https://upload.wikimedia.org/t/640px-Beans.PNG", extmetadata: {} }],
      },
      "444": {
        pageid: 444, ns: 6, title: "File:Scan.tif", index: 4,
        imageinfo: [{ url: "https://upload.wikimedia.org/a/Scan.tif", thumburl: "https://upload.wikimedia.org/t/Scan.tif.png", extmetadata: {} }],
      },
      "555": {
        pageid: 555, ns: 6, title: "File:Doc.pdf", index: 5,
        imageinfo: [{ url: "https://upload.wikimedia.org/a/Doc.pdf", extmetadata: {} }],
      },
    },
  },
};

const okResponse = (body: unknown = SAMPLE) =>
  new Response(JSON.stringify(body), { status: 200, headers: { "content-type": "application/json" } });

describe("TtlCache", () => {
  it("expira após o ttl", () => {
    let t = 0;
    const c = new TtlCache<number>(1000, 10, () => t);
    c.set("a", 1);
    t = 999;
    expect(c.get("a")).toBe(1);
    t = 1000;
    expect(c.get("a")).toBeUndefined();
    expect(c.size).toBe(0);
  });
  it("respeita maxEntries removendo o mais antigo", () => {
    const c = new TtlCache<number>(1000, 2, () => 0);
    c.set("a", 1);
    c.set("b", 2);
    c.set("c", 3);
    expect(c.get("a")).toBeUndefined();
    expect(c.get("b")).toBe(2);
    expect(c.get("c")).toBe(3);
  });
  it("regravar uma chave a torna a mais nova", () => {
    const c = new TtlCache<number>(1000, 2, () => 0);
    c.set("a", 1);
    c.set("b", 2);
    c.set("a", 9);
    c.set("c", 3);
    expect(c.get("b")).toBeUndefined();
    expect(c.get("a")).toBe(9);
  });
});

describe("searchWikimedia", () => {
  it("mapeia imagens, remove HTML do autor, descarta svg/tif/pdf e mantém a ordem", async () => {
    const f = vi.fn(async () => okResponse());
    const out = await searchWikimedia("coffee", f as unknown as typeof fetch);
    expect(out).toEqual([
      { url: "https://upload.wikimedia.org/a/Cup_of_coffee.jpg", thumbUrl: "https://upload.wikimedia.org/t/640px-Cup_of_coffee.jpg", title: "Cup of coffee", author: "Jo & Co", license: "CC BY-SA 4.0" },
      { url: "https://upload.wikimedia.org/a/Beans.PNG", thumbUrl: "https://upload.wikimedia.org/t/640px-Beans.PNG", title: "Beans", author: "", license: "" },
    ]);
  });

  it("monta a URL da API com os parâmetros certos, User-Agent genérico e timeout", async () => {
    const f = vi.fn(async (_u: string | URL | Request, _i?: RequestInit) => okResponse({ batchcomplete: "" }));
    expect(await searchWikimedia("airport boarding gate", f as unknown as typeof fetch)).toEqual([]);
    const [url, init] = f.mock.calls[0]!;
    const u = new URL(String(url));
    expect(u.origin + u.pathname).toBe("https://commons.wikimedia.org/w/api.php");
    expect(u.searchParams.get("gsrsearch")).toBe("filetype:bitmap airport boarding gate");
    expect(u.searchParams.get("gsrnamespace")).toBe("6");
    expect(u.searchParams.get("gsrlimit")).toBe("6");
    expect(u.searchParams.get("iiurlwidth")).toBe("640");
    expect(u.searchParams.get("iiprop")).toBe("url|extmetadata");
    expect((init!.headers as Record<string, string>)["User-Agent"]).toBe(USER_AGENT);
    expect(USER_AGENT).toBe("OhMyEnglish/0.1 (educational, non-commercial)");
    expect(init!.signal).toBeInstanceOf(AbortSignal);
  });

  it("máximo de 5 imagens", async () => {
    const pages = Object.fromEntries(
      Array.from({ length: 8 }, (_, i) => [String(i), { title: `File:P${i}.jpg`, index: i, imageinfo: [{ url: `https://upload.wikimedia.org/x/${i}.jpg`, thumburl: `https://upload.wikimedia.org/x/t${i}.jpg` }] }]),
    );
    const out = await searchWikimedia("x", (async () => okResponse({ query: { pages } })) as unknown as typeof fetch);
    expect(out).toHaveLength(5);
  });

  it("páginas sem imageinfo ou com URL inválida (javascript:) são descartadas", async () => {
    const pages = {
      a: { title: "File:A.jpg", index: 1 },
      b: { title: "File:B.jpg", index: 2, imageinfo: [{ url: "javascript:alert(1).jpg" }] },
      c: { title: "File:C.jpg", index: 3, imageinfo: [{ url: "https://upload.wikimedia.org/x/c.jpg" }] },
    };
    const out = await searchWikimedia("x", (async () => okResponse({ query: { pages } })) as unknown as typeof fetch);
    expect(out.map((i) => i.title)).toEqual(["C"]);
    expect(out[0]!.thumbUrl).toBe("https://upload.wikimedia.org/x/c.jpg"); // sem thumb, usa a original
  });

  it("resposta com `error` lança; sem `query` é lista vazia legítima", async () => {
    const withError = (async () => okResponse({ error: { code: "internal_api_error", info: "x" } })) as unknown as typeof fetch;
    await expect(searchWikimedia("x", withError)).rejects.toThrow(/wikimedia API error/);
    const noQuery = (async () => okResponse({ batchcomplete: "" })) as unknown as typeof fetch;
    expect(await searchWikimedia("x", noQuery)).toEqual([]);
  });

  it("aceita só https do host upload.wikimedia.org (e thumb.wikimedia.org nas miniaturas)", async () => {
    const mk = (i: number, url: string, thumburl?: string) => [String(i), { title: `File:F${i}.jpg`, index: i, imageinfo: [{ url, thumburl }] }];
    const pages = Object.fromEntries([
      mk(1, "http://upload.wikimedia.org/a.jpg"), // http
      mk(2, "https://evil.example.com/a.jpg"), // outro host
      mk(3, "https://upload.wikimedia.org.evil.com/a.jpg"), // host parecido
      mk(4, "https://upload.wikimedia.org/ok.jpg", "https://evil.example.com/t.jpg"), // thumb ruim -> usa original
      mk(5, "https://upload.wikimedia.org/ok2.jpg", "https://thumb.wikimedia.org/t/ok2.jpg?utm_source=commons"),
    ]);
    const out = await searchWikimedia("x", (async () => okResponse({ query: { pages } })) as unknown as typeof fetch);
    expect(out.map((i) => i.title)).toEqual(["F4", "F5"]);
    expect(out[0]!.thumbUrl).toBe("https://upload.wikimedia.org/ok.jpg");
    expect(out[1]!.thumbUrl).toBe("https://thumb.wikimedia.org/t/ok2.jpg?utm_source=commons");
  });

  it("autor: entidades decodificadas antes de remover tags (&lt;script&gt; não deixa '<')", async () => {
    const pages = {
      a: { title: "File:A.jpg", index: 1, imageinfo: [{ url: "https://upload.wikimedia.org/a.jpg",
        extmetadata: { Artist: { value: "Ann &lt;script&gt;alert(1)&lt;/script&gt; &amp;lt; <b>Bob</b> &lt;img" }, LicenseShortName: { value: "CC &lt;0" } } }] },
    };
    const [img] = await searchWikimedia("x", (async () => okResponse({ query: { pages } })) as unknown as typeof fetch);
    expect(img!.author).not.toMatch(/[<>]/);
    expect(img!.author).toContain("Ann");
    expect(img!.author).toContain("Bob");
    expect(img!.license).not.toMatch(/[<>]/);
  });

  it("HTTP de erro lança", async () => {
    const f = (async () => new Response("no", { status: 503 })) as unknown as typeof fetch;
    await expect(searchWikimedia("x", f)).rejects.toThrow(/503/);
  });
});

describe("GET /images", () => {
  let app: FastifyInstance;
  let token: string;
  let fetchMock: ReturnType<typeof vi.fn>;

  async function setup(impl: () => Promise<Response>): Promise<void> {
    fetchMock = vi.fn(impl);
    app = await buildApp({ dbPath: ":memory:", jwtSecret: "t", fetchImpl: fetchMock as unknown as typeof fetch });
    token = (
      await app.inject({ method: "POST", url: "/auth/register", payload: { name: "Ana", email: "ana@x.com", password: "senha-forte-1" } })
    ).json().token;
  }
  const get = (q: string | undefined, t: string | null = token) =>
    app.inject({
      method: "GET",
      url: q === undefined ? "/images" : `/images?q=${encodeURIComponent(q)}`,
      headers: t ? { authorization: `Bearer ${t}` } : {},
    });

  afterEach(async () => {
    await app.close();
  });

  it("devolve 2 imagens e Cache-Control; 2ª chamada (caixa diferente) usa o cache", async () => {
    await setup(async () => okResponse());
    const a = await get("Coffee");
    expect(a.statusCode).toBe(200);
    expect(a.json().images).toHaveLength(2);
    expect(a.headers["cache-control"]).toBe("private, max-age=86400");
    const b = await get("  coffee ");
    expect(b.json().images).toHaveLength(2);
    expect(fetchMock).toHaveBeenCalledTimes(1);
    await get("tea");
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("fetch lançando -> 200 {images:[]} e a próxima chamada tenta de novo (vazio de erro não é cacheado)", async () => {
    let fail = true;
    await setup(async () => {
      if (fail) throw new Error("boom");
      return okResponse();
    });
    const a = await get("coffee");
    expect(a.statusCode).toBe(200);
    expect(a.json()).toEqual({ images: [] });
    expect(a.headers["cache-control"]).toBe("no-store");
    fail = false;
    const b = await get("coffee");
    expect(b.json().images).toHaveLength(2);
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("HTTP 500 e JSON inválido do upstream também viram {images:[]}", async () => {
    await setup(async () => new Response("<html>", { status: 500 }));
    expect((await get("a")).json()).toEqual({ images: [] });
    await app.close();
    await setup(async () => new Response("<html>not json", { status: 200 }));
    const r = await get("a");
    expect(r.statusCode).toBe(200);
    expect(r.json()).toEqual({ images: [] });
  });

  it("resultado vazio com sucesso: Cache-Control no-store e cache de só 5 minutos", async () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    try {
      await setup(async () => okResponse({ batchcomplete: "" }));
      const a = await get("zzzz");
      expect(a.headers["cache-control"]).toBe("no-store");
      const b = await get("zzzz");
      expect(b.headers["cache-control"]).toBe("no-store");
      expect(fetchMock).toHaveBeenCalledTimes(1);
      vi.setSystemTime(Date.now() + 5 * 60 * 1000 + 1000);
      await get("zzzz");
      expect(fetchMock).toHaveBeenCalledTimes(2);
    } finally {
      vi.useRealTimers();
    }
  });

  it("resposta da API com `error` vira {images:[]} sem cachear", async () => {
    await setup(async () => okResponse({ error: { code: "x" } }));
    expect((await get("coffee")).json()).toEqual({ images: [] });
    await get("coffee");
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("higieniza q: símbolos viram espaço; só símbolos -> 400; acentos e hífen/apóstrofo preservados", async () => {
    await setup(async () => okResponse());
    for (const q of ["!!!", "***", "<>"]) expect((await get(q)).statusCode, q).toBe(400);
    await get("café  \"au-lait\" don't; drop|table");
    const url = new URL(String(fetchMock.mock.calls[0]![0]));
    expect(url.searchParams.get("gsrsearch")).toBe("filetype:bitmap café au-lait don't drop table");
    // mesma busca higienizada compartilha cache
    await get("CAFÉ au-lait don't drop table");
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("q vazio, só espaços, ausente ou com 81 chars -> 400; 80 chars ok", async () => {
    await setup(async () => okResponse());
    for (const q of ["", "   ", undefined, "a".repeat(81)]) {
      const r = await get(q);
      expect(r.statusCode, String(q)).toBe(400);
      expect(r.json().error.code).toBe("VALIDATION_ERROR");
    }
    expect((await get("a".repeat(80))).statusCode).toBe(200);
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("sem token -> 401 e não chama o Wikimedia", async () => {
    await setup(async () => okResponse());
    const r = await get("coffee", null);
    expect(r.statusCode).toBe(401);
    expect(fetchMock).not.toHaveBeenCalled();
  });
});

describe("limites por usuário e junção de requisições", () => {
  let app: FastifyInstance;
  afterEach(async () => {
    await app.close();
  });
  const register = async (email: string) =>
    (await app.inject({ method: "POST", url: "/auth/register", payload: { name: "U", email, password: "senha-forte-1" } })).json().token as string;
  const get = (q: string, t: string) =>
    app.inject({ method: "GET", url: `/images?q=${q}`, headers: { authorization: `Bearer ${t}` } });

  it("31ª busca no mesmo minuto -> 429 RATE_LIMITED; outro usuário não é afetado", async () => {
    app = await buildApp({ dbPath: ":memory:", jwtSecret: "t", fetchImpl: (async () => okResponse()) as unknown as typeof fetch });
    const a = await register("a@x.com");
    const b = await register("b@x.com");
    for (let i = 0; i < 30; i++) expect((await get("coffee", a)).statusCode).toBe(200);
    const over = await get("coffee", a);
    expect(over.statusCode).toBe(429);
    expect(over.json().error.code).toBe("RATE_LIMITED");
    expect((await get("coffee", b)).statusCode).toBe(200);
  });

  it("requisições simultâneas ao mesmo q chamam o Wikimedia uma vez só", async () => {
    let release!: () => void;
    const gate = new Promise<void>((r) => (release = r));
    const f = vi.fn(async () => {
      await gate;
      return okResponse();
    });
    app = await buildApp({ dbPath: ":memory:", jwtSecret: "t", fetchImpl: f as unknown as typeof fetch });
    const t = await register("a@x.com");
    const calls = [get("Coffee", t), get("coffee", t), get("coffee", t)];
    await new Promise((r) => setTimeout(r, 50));
    release();
    const res = await Promise.all(calls);
    expect(res.map((r) => r.statusCode)).toEqual([200, 200, 200]);
    expect(f).toHaveBeenCalledTimes(1);
  });
});
