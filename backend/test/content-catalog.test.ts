// Depende do conteúdo gerado (`npm run content:build`): 50 aulas em cada trilha.
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { buildTrack } from "../scripts/build-content.mjs";
import { loadContent } from "../src/content/loader.js";

const TRACK_IDS = ["basics", "tech", "work", "study", "travel"];

describe("catálogo completo", () => {
  it("tem 5 trilhas com exatamente 50 aulas e 5 unidades cada", () => {
    const c = loadContent();
    expect(c.tracks.map((t) => t.id)).toEqual(TRACK_IDS);
    for (const t of c.tracks) {
      expect(t.units, t.id).toHaveLength(5);
      expect(c.lessonsByTrack.get(t.id)?.length, t.id).toBe(50);
    }
  });

  it("as ordens terminadas em 9 e 0 são conversation (10 por trilha) e as demais standard", () => {
    const c = loadContent();
    for (const id of TRACK_IDS) {
      const lessons = c.lessonsByTrack.get(id) ?? [];
      expect(lessons.filter((l) => l.kind === "conversation"), id).toHaveLength(10);
      for (const l of lessons) {
        expect(l.kind, l.id).toBe(l.order % 10 === 9 || l.order % 10 === 0 ? "conversation" : "standard");
      }
    }
  });

  it.each(TRACK_IDS)("%s: content/lessons está em dia com content-src", (id) => {
    const { lessons, errors } = buildTrack(id);
    expect(errors).toEqual([]);
    for (const l of lessons) {
      const file = new URL(`../content/lessons/${l.id}.json`, import.meta.url);
      expect(readFileSync(file, "utf8"), l.id).toBe(`${JSON.stringify(l, null, 2)}\n`);
    }
  });
});
