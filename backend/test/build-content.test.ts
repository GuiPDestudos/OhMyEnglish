import { describe, expect, it } from "vitest";
import { buildLesson, checkSource, expandAnswer } from "../scripts/build-content.mjs";
import { LessonSchema } from "../src/content/schema.js";
import { validateContent } from "../src/content/validate.js";

const vocab = ["towel", "key", "bed", "lamp", "door", "soap"].map((t, i) => [t, `pt ${i}`, "🛎🔑🛏💡🚪🧼".match(/./gu)![i]!, `photo of ${t}`, `I need the ${t} now.`]);
const scene = ["Mia", "👩", "No hotel."];

const standard = () => ({
  order: 3, title: "Rooms", level: 1, vocab: structuredClone(vocab), scene,
  turns: [1, 2, 3, 4].map((n) => ({
    text: `Question ${n}?`, pt: "Pergunta?", ok: ["Yeah, sure.", "Boa."],
    bad: [["I am a towel.", "Não."], ["Blue.", "Não."]],
  })),
});

const conversation = () => ({
  order: 9, title: "Talk: rooms", level: 1, kind: "conversation", vocab: structuredClone(vocab), scene,
  turns: [1, 2, 3, 4, 5].map(() => ({
    text: "Need anything?", pt: "Precisa?", goalPt: "Peça uma toalha.", hint: "I need...", feedbackPt: "Boa.",
    answers: ["I need a towel", "(Yes,) a towel", "[Can|Could] I get a towel"],
  })),
});

const asTrack = (l: unknown) => ({ ...LessonSchema.parse(l), order: 1 });
const track = { id: "travel", title: "T", emoji: "✈️", description: "d", color: "#FF7A59", units: [{ title: "u" }] };

describe("expandAnswer", () => {
  it("opcionais, alternativas, pontuação e maiúscula", () => {
    expect(expandAnswer("(Yes,) I [need|want] a room")).toEqual([
      "Yes, I need a room", "Yes, I want a room", "I need a room", "I want a room",
    ]);
    expect(expandAnswer("(Hi,) thanks")).toEqual(["Hi, thanks", "Thanks"]);
    expect(expandAnswer("A [b|b] c")).toEqual(["A b c"]);
    expect(expandAnswer("My name is {*}")).toEqual(["My name is {*}"]);
  });
});

describe("checkSource", () => {
  it("aceita as fontes válidas", () => {
    expect(checkSource(standard())).toEqual([]);
    expect(checkSource(conversation())).toEqual([]);
  });
  it("ordem x tipo, vocab e turnos", () => {
    expect(checkSource({ ...standard(), order: 9 }).join()).toContain("deve ser conversation");
    expect(checkSource({ ...conversation(), order: 8 }).join()).toContain("não pode ser conversation");
    const s = standard();
    s.vocab[0]![4] = "No word here.";
    s.vocab[1]![2] = s.vocab[2]![2]!;
    s.turns[0]!.bad.pop();
    const out = checkSource(s).join("\n");
    expect(out).toContain("exatamente 1 vez");
    expect(out).toContain("emojis repetidos");
    expect(out).toContain("bad deve ter 2 pares");
  });
  it("answers: quantidade, algarismos e padrão malformado", () => {
    const c = conversation();
    c.turns.pop();
    c.turns[0]!.answers = ["a room", "another room"];
    c.turns[1]!.answers = ["Room 12", "(a (b) c) room", "{*}"];
    const out = checkSource(c).join("\n");
    expect(out).toContain("5 turns");
    expect(out).toContain("pelo menos 3 answers");
    expect(out).toContain("sem algarismos");
    expect(out).toContain("mal formados");
    expect(out).toContain("aberta demais");
  });
});

describe("buildLesson", () => {
  it("aula comum: determinística, 6 questões e válida no servidor", () => {
    const a = buildLesson("travel", standard());
    expect(a).toEqual(buildLesson("travel", standard()));
    expect(a).toMatchObject({ id: "travel-03", kind: "standard", speakingEnabled: false });
    expect(a.quiz).toHaveLength(6);
    expect(a.dialogue!.nodes[3]!.choices.filter((c) => c.correct)[0]!.next).toBe("END");
    expect(validateContent([track], [asTrack(a)], undefined)).toEqual([]);
  });
  it("conversação: expande answers, fala ligada e válida no servidor", () => {
    const a = buildLesson("travel", conversation());
    expect(a).toMatchObject({ id: "travel-09", kind: "conversation", speakingEnabled: true });
    expect(a).not.toHaveProperty("quiz");
    expect(a.conversation!.turns[0]!.answers).toEqual([
      "I need a towel", "Yes, a towel", "A towel", "Can I get a towel", "Could I get a towel",
    ]);
    expect(validateContent([track], [asTrack(a)], undefined)).toEqual([]);
  });
});
