import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { gradeSpeech } from "../src/lessons/speech.js";

interface Vector {
  name: string;
  heard: string;
  answers: string[];
  exact: boolean;
  close: boolean;
  score: number;
  bestAnswer: string;
  missing: string[];
  extras: string[];
  skipDetail?: boolean;
}

const vectors = JSON.parse(readFileSync(new URL("./fixtures/speech-vectors.json", import.meta.url), "utf8")) as Vector[];

describe("gradeSpeech (vetores compartilhados com o app)", () => {
  it.each(vectors)("$name", (v) => {
    const r = gradeSpeech(v.heard, v.answers);
    expect(r).toMatchObject({ exact: v.exact, close: v.close, bestAnswer: v.bestAnswer });
    expect(r.score).toBeCloseTo(v.score, 5);
    if (v.skipDetail) return;
    expect(r.words.filter((w) => !w.ok).map((w) => w.text)).toEqual(v.missing);
    expect(r.extras).toEqual(v.extras);
  });
});

describe("gradeSpeech (regras)", () => {
  it("contrações sem apóstrofo e negações", () => {
    expect(gradeSpeech("im sure I cant go", ["I'm sure I can't go"]).exact).toBe(true);
    expect(gradeSpeech("we wont stop", ["We will not stop"]).exact).toBe(true);
    expect(gradeSpeech("lets go", ["Let's go"]).exact).toBe(true);
  });
  it("curinga consome no máximo 3 palavras sem custo", () => {
    expect(gradeSpeech("my name is a b c", ["My name is {*}"]).exact).toBe(true);
    const r = gradeSpeech("my name is a b c d", ["My name is {*}"]);
    expect(r.exact).toBe(false);
    expect(r.extras).toHaveLength(1);
  });
  it("sem respostas ou resposta sem palavras nunca é exata", () => {
    expect(gradeSpeech("hi", []).exact).toBe(false);
    expect(gradeSpeech("", ["um"]).exact).toBe(false);
    expect(gradeSpeech("hi", ["..."]).exact).toBe(false);
  });
});
