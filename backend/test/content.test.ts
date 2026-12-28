import { describe, expect, it } from "vitest";
import { ContentError, loadContent } from "../src/content/loader.js";
import { validateContent } from "../src/content/validate.js";
import type { Lesson, StandardLesson, Track } from "../src/content/schema.js";
import { conversationLesson } from "./helpers.js";

const TERMS = ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot"];

function makeTrack(over: Partial<Track> = {}): Track {
  return { id: "t1", title: "Trilha", emoji: "💬", description: "desc", color: "#5B4BDB", units: [{ title: "Um" }], ...over };
}

/** Lição mínima válida: 6 termos, diálogo n1 -> n2 -> n3 -> END, 5 questões. */
function makeLesson(over: Partial<StandardLesson> = {}): StandardLesson {
  const vocab = TERMS.map((term, i) => ({
    id: `v${i + 1}`,
    term,
    meaningPt: `significado ${i + 1}`,
    emoji: "🙂",
    imageQuery: `photo of ${term}`,
    example: `Say ${term} to me.`,
  }));
  const node = (n: number, next: string, term: string) => ({
    id: `n${n}`,
    text: `Hey, ${term}?`,
    translationPt: "tradução",
    choices: [
      { id: `n${n}c1`, text: `Yeah, ${term}!`, correct: true, feedbackPt: "Natural.", next },
      { id: `n${n}c2`, text: "I shall not.", correct: false, feedbackPt: "Formal demais.", next: `n${n}` },
    ],
  });
  return {
    id: "l1",
    trackId: "t1",
    order: 1,
    title: "Aula",
    level: 1,
    kind: "standard",
    speakingEnabled: false,
    vocab,
    dialogue: {
      characterName: "Sam",
      characterEmoji: "🧑",
      settingPt: "Na rua",
      startNodeId: "n1",
      nodes: [node(1, "n2", "alpha"), node(2, "n3", "bravo"), node(3, "END", "foxtrot")],
    },
    quiz: [
      { id: "q1", type: "image_to_word", vocabId: "v1", prompt: "What is this?", options: ["alpha", "bravo", "charlie"], answer: "alpha" },
      { id: "q2", type: "audio_to_image", vocabId: "v2", prompt: "Listen", options: ["v1", "v2", "v3", "v4"], answer: "v2" },
      { id: "q3", type: "fill_blank", vocabId: "v3", prompt: "Say ___ to me.", options: ["charlie", "delta"], answer: "charlie" },
      { id: "q4", type: "image_to_word", vocabId: "v4", prompt: "What is this?", options: ["delta", "echo"], answer: "delta" },
      { id: "q5", type: "fill_blank", vocabId: "v5", prompt: "I love ___ so much.", options: ["echo", "foxtrot", "alpha"], answer: "echo" },
    ],
    ...over,
  };
}

const run = (lessons: Lesson[], tracks: Track[] = [makeTrack()], files?: Map<Lesson, string>) =>
  validateContent(tracks, lessons, files);

function clone<T>(x: T): T {
  return structuredClone(x);
}

describe("conteúdo real", () => {
  it("passa em todas as regras (validateContent === [])", () => {
    const c = loadContent();
    expect(validateContent(c.tracks, [...c.lessons.values()])).toEqual([]);
  });

  it("mantém as 10 aulas da v1: 6 termos, 5 questões dos 3 tipos e fala no nível 2", () => {
    const c = loadContent();
    expect(c.tracks.map((t) => t.id)).toEqual(["basics", "tech", "work", "study", "travel"]);
    for (const t of c.tracks) {
      for (const n of ["01", "02"]) {
        const l = c.lessons.get(`${t.id}-${n}`)!;
        expect(l.kind).toBe("standard");
        if (l.kind !== "standard") continue;
        expect(l.vocab).toHaveLength(6);
        expect(l.speakingEnabled).toBe(l.level >= 2);
        expect(l.quiz).toHaveLength(5);
        expect(new Set(l.quiz.map((q) => q.type)).size).toBe(3);
      }
    }
  });

  it("falha para diretório de conteúdo inexistente", () => {
    expect(() => loadContent("test/fixtures-nao-existe")).toThrow();
  });
});

describe("fixture base", () => {
  it("é válida", () => {
    expect(run([makeLesson()])).toEqual([]);
  });
});

describe("regra 1: ids únicos", () => {
  it("trilhas duplicadas", () => {
    const v = run([makeLesson()], [makeTrack(), makeTrack()]);
    expect(v.join("\n")).toContain("track t1: duplicate track id");
  });
  it("lições duplicadas (globais)", () => {
    const a = makeLesson();
    const b = makeLesson({ order: 2 });
    expect(run([a, b]).join("\n")).toContain("l1: duplicate lesson id");
  });
  it("vocab, nós, escolhas e questões duplicados", () => {
    const l = makeLesson();
    l.vocab[1]!.id = "v1";
    l.dialogue.nodes[1]!.id = "n1";
    l.dialogue.nodes[2]!.choices[0]!.id = "n1c1";
    l.quiz[1]!.id = "q1";
    const out = run([l]).join("\n");
    expect(out).toContain("l1: duplicate vocab id 'v1'");
    expect(out).toContain("l1: duplicate node id 'n1'");
    expect(out).toContain("l1: duplicate choice id 'n1c1'");
    expect(out).toContain("l1: duplicate question id 'q1'");
  });
});

describe("regra 2: trilha, ordem e arquivo", () => {
  it("trackId inexistente", () => {
    expect(run([makeLesson({ trackId: "zzz" })]).join("\n")).toContain("l1: unknown trackId 'zzz'");
  });
  it("order com buraco", () => {
    const v = run([makeLesson({ order: 2 })]).join("\n");
    expect(v).toContain("track t1: lesson order must be contiguous");
  });
  it("order duplicado", () => {
    const v = run([makeLesson({ id: "a", order: 1 }), makeLesson({ id: "b", order: 1 })]).join("\n");
    expect(v).toContain("track t1: lesson order must be contiguous");
  });
  it("nome do arquivo diferente do id", () => {
    const l = makeLesson();
    const v = run([l], [makeTrack()], new Map([[l, "outro"]])).join("\n");
    expect(v).toContain("l1: file name 'outro.json' does not match lesson id");
  });
});

describe("regra 3: speakingEnabled só em level >= 2", () => {
  it("level 1 com speaking falha", () => {
    expect(run([makeLesson({ speakingEnabled: true, level: 1 })]).join("\n")).toContain(
      "l1: speakingEnabled requires level >= 2",
    );
  });
  it("level 2 com speaking passa", () => {
    expect(run([makeLesson({ speakingEnabled: true, level: 2 })])).toEqual([]);
  });
});

describe("regra 4: diálogo", () => {
  it("startNodeId inexistente", () => {
    const l = makeLesson();
    l.dialogue.startNodeId = "zz";
    expect(run([l]).join("\n")).toContain("l1: startNodeId 'zz' does not exist");
  });
  it("next apontando para nó inexistente", () => {
    const l = makeLesson();
    l.dialogue.nodes[0]!.choices[0]!.next = "n9";
    expect(run([l]).join("\n")).toContain("l1: choice n1c1 next 'n9' is not a node or END");
  });
  it("nó inalcançável", () => {
    const l = makeLesson();
    l.dialogue.nodes[0]!.choices[0]!.next = "n3"; // n2 fica órfão
    expect(run([l]).join("\n")).toContain("l1: node n2 is unreachable from startNodeId");
  });
  it("nó sem escolha correta / com duas corretas", () => {
    const l = makeLesson();
    l.dialogue.nodes[0]!.choices[0]!.correct = false;
    l.dialogue.nodes[1]!.choices[1]!.correct = true;
    const out = run([l]).join("\n");
    expect(out).toContain("l1: node n1 must have exactly 1 correct choice, has 0");
    expect(out).toContain("l1: node n2 must have exactly 1 correct choice, has 2");
  });
  it("ciclo no caminho correto", () => {
    const l = makeLesson();
    l.dialogue.nodes[2]!.choices[0]!.next = "n1";
    expect(run([l]).join("\n")).toContain("l1: correct path has a cycle at node n1");
  });
  it("caminho correto que nunca chega a END (laço em si mesmo)", () => {
    const l = makeLesson();
    l.dialogue.nodes[2]!.choices[0]!.next = "n3";
    expect(run([l]).join("\n")).toContain("l1: correct path has a cycle at node n3");
  });
  it("escolha errada que não volta ao próprio nó", () => {
    const l = makeLesson();
    l.dialogue.nodes[0]!.choices[1]!.next = "n2";
    expect(run([l]).join("\n")).toContain("l1: wrong choice n1c2 must have next equal to its own node 'n1'");
  });
  it("quantidade de nós e de escolhas", () => {
    const l = makeLesson();
    l.dialogue.nodes[2]!.choices.pop();
    expect(run([l]).join("\n")).toContain("l1: node n3 must have 2-3 choices, has 1");
    const m = makeLesson();
    m.dialogue.nodes.pop();
    m.dialogue.nodes[1]!.choices[0]!.next = "END";
    m.dialogue.nodes.pop();
    expect(run([m]).join("\n")).toContain("l1: dialogue must have 3-5 nodes");
  });
});

describe("regra 5: quiz", () => {
  it("quantidade de questões", () => {
    const l = makeLesson();
    l.quiz = l.quiz.slice(0, 3);
    expect(run([l]).join("\n")).toContain("l1: quiz must have 4-6 questions, has 3");
  });
  it("vocabId inexistente", () => {
    const l = makeLesson();
    l.quiz[0]!.vocabId = "v99";
    expect(run([l]).join("\n")).toContain("l1: quiz q1 vocabId 'v99' not in lesson vocab");
  });
  it("answer fora das opções (mensagem com o id afetado)", () => {
    const l = makeLesson({ id: "basics-01" });
    l.quiz[2]!.answer = "heyy";
    const v = run([l], [makeTrack()]).join("\n");
    expect(v).toContain("basics-01: quiz q3 answer 'heyy' not in options");
  });
  it("opções repetidas ou em número errado", () => {
    const l = makeLesson();
    l.quiz[0]!.options = ["alpha", "alpha"];
    l.quiz[3]!.options = ["delta"];
    const out = run([l]).join("\n");
    expect(out).toContain("l1: quiz q1 has duplicate options");
    expect(out).toContain("l1: quiz q4 must have 2-4 options, has 1");
  });
  it("image_to_word: answer deve ser o term do vocabId e opções devem ser termos", () => {
    const l = makeLesson();
    l.quiz[0]!.options = ["alpha", "bravo", "banana"];
    l.quiz[3]!.answer = "echo"; // vocabId v4 = delta
    const out = run([l]).join("\n");
    expect(out).toContain("l1: quiz q1 option 'banana' is not a vocab term");
    expect(out).toContain("l1: quiz q4 answer 'echo' must be the term 'delta' of vocabId 'v4'");
  });
  it("audio_to_image: opções são vocabIds e answer = vocabId", () => {
    const l = makeLesson();
    l.quiz[1]!.options = ["v1", "bravo"];
    l.quiz[1]!.answer = "v1";
    const out = run([l]).join("\n");
    expect(out).toContain("l1: quiz q2 option 'bravo' is not a vocabId");
    expect(out).toContain("l1: quiz q2 answer 'v1' must equal vocabId 'v2'");
  });
  it("fill_blank: exatamente um ___", () => {
    const l = makeLesson();
    l.quiz[2]!.prompt = "Say it to me.";
    l.quiz[4]!.prompt = "___ and ___ here";
    const out = run([l]).join("\n");
    expect(out).toContain("l1: quiz q3 fill_blank prompt must contain exactly one '___', has 0");
    expect(out).toContain("l1: quiz q5 fill_blank prompt must contain exactly one '___', has 2");
  });
  it("vocab que não aparece em quiz nem em diálogo", () => {
    const l = makeLesson();
    l.vocab[5]!.term = "zulu"; // não está no quiz (v6 não é vocabId) nem no diálogo
    const out = run([l]).join("\n");
    expect(out).toContain("l1: vocab 'zulu' is not used in quiz or dialogue");
  });
  it("vocab que aparece só no diálogo (case-insensitive) é aceito", () => {
    const l = makeLesson();
    l.vocab[5]!.term = "Zulu";
    l.dialogue.nodes[0]!.text = "Hey, zulu?";
    expect(run([l]).join("\n")).not.toContain("not used in quiz or dialogue");
  });
});

describe("regra 6: informalidade", () => {
  it("palavra formal no exemplo, no nó e na escolha correta", () => {
    const l = makeLesson();
    l.vocab[0]!.example = "Furthermore, say alpha.";
    l.dialogue.nodes[0]!.text = "Whom do you call?";
    l.dialogue.nodes[1]!.choices[0]!.text = "I shall go, bravo.";
    const out = run([l]).join("\n");
    expect(out).toContain("l1: vocab v1 example contains formal word 'furthermore'");
    expect(out).toContain("l1: node n1 text contains formal word 'whom'");
    expect(out).toContain("l1: choice n2c1 text contains formal word 'shall'");
  });
  it("frase 'I would like to inquire' (case-insensitive)", () => {
    const l = makeLesson();
    l.vocab[2]!.example = "i would like to inquire about charlie";
    expect(run([l]).join("\n")).toContain("contains formal word 'I would like to inquire'");
  });
  it("palavra inteira: 'marshall' não dispara 'shall'", () => {
    const l = makeLesson();
    l.vocab[0]!.example = "Say alpha, Marshall.";
    expect(run([l])).toEqual([]);
  });
  it("escolha ERRADA pode ser formal (é o ponto)", () => {
    expect(run([makeLesson()])).toEqual([]); // a fixture já usa "I shall not." como errada
  });
});

describe("regra 7: cor e emoji", () => {
  it("cor inválida (minúscula, curta, sem #)", () => {
    for (const color of ["#5b4bdb", "#FFF", "5B4BDB", "#GGGGGG"]) {
      expect(run([makeLesson()], [makeTrack({ color })]).join("\n")).toContain("track t1: invalid color");
    }
  });
  it("emoji vazio na trilha e no vocab", () => {
    const l = makeLesson();
    l.vocab[0]!.emoji = " ";
    const out = validateContent([makeTrack({ emoji: "" })], [l]).join("\n");
    expect(out).toContain("track t1: empty emoji");
    expect(out).toContain("l1: vocab v1 has empty emoji");
  });
});

describe("loader", () => {
  it("ContentError reúne várias violações", () => {
    const a = clone(makeLesson());
    a.quiz[0]!.answer = "x";
    a.speakingEnabled = true;
    const v = run([a]);
    expect(v.length).toBeGreaterThanOrEqual(2);
    const e = new ContentError(v);
    expect(e.violations).toHaveLength(v.length);
    expect(e.message).toContain("speakingEnabled");
    expect(e.message).toContain("answer 'x'");
  });
});

describe("conversação", () => {
  const talk = (): Extract<Lesson, { kind: "conversation" }> => ({ ...conversationLesson(1), level: 1 });

  it("é válida, mesmo com speaking em level 1", () => {
    expect(run([talk()])).toEqual([]);
  });
  it("5 turns, ids únicos, speaking ligado", () => {
    const l = talk();
    l.speakingEnabled = false;
    l.conversation.turns.pop();
    l.conversation.turns[1]!.id = "t1";
    const out = run([l]).join("\n");
    expect(out).toContain("t1-01: conversation must have 5 turns, has 4");
    expect(out).toContain("t1-01: duplicate turn id 't1'");
    expect(out).toContain("t1-01: conversation requires speakingEnabled");
  });
  it("answers vazias ou que o corretor não aceitaria", () => {
    const l = talk();
    l.conversation.turns[0]!.answers = [];
    l.conversation.turns[1]!.answers = ["um..."];
    l.conversation.turns[2]!.answers = ["My name is {*}"];
    const out = run([l]).join("\n");
    expect(out).toContain("t1-01: turn t1 has no answers");
    expect(out).toContain("t1-01: turn t2 answer 'um...' is not accepted");
    expect(out).not.toContain("turn t3");
  });
  it("informalidade em text e answers", () => {
    const l = talk();
    l.conversation.turns[0]!.text = "Whom do you call?";
    l.conversation.turns[1]!.answers = ["I shall go"];
    const out = run([l]).join("\n");
    expect(out).toContain("t1-01: turn t1 text contains formal word 'whom'");
    expect(out).toContain("t1-01: turn t2 answer contains formal word 'shall'");
  });
});

describe("unidades e repetição na trilha", () => {
  it("unidades insuficientes para o número de aulas", () => {
    const lessons = Array.from({ length: 11 }, (_, i) => makeLesson({ id: `l${i + 1}`, order: i + 1 }));
    expect(run(lessons).join("\n")).toContain("track t1: needs 2 units for 11 lessons, has 1");
  });
  it("título e termo repetidos (sem diferenciar maiúsculas)", () => {
    const b = makeLesson({ id: "l2", order: 2, title: "AULA" });
    b.vocab[0]!.term = "Alpha";
    const out = run([makeLesson(), b]).join("\n");
    expect(out).toContain("l2: title 'AULA' already used in track t1 (l1)");
    expect(out).toContain("l2: term 'Alpha' already used in track t1 (l1)");
  });
  it("o mesmo título e termo em trilhas diferentes é permitido", () => {
    const b = makeLesson({ id: "l2", trackId: "t2" });
    expect(run([makeLesson(), b], [makeTrack(), makeTrack({ id: "t2" })])).toEqual([]);
  });
});
