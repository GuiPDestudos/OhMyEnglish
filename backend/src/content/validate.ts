import type { Lesson, Track } from "./schema.js";

const FORMAL_WORDS = ["shall", "whom", "furthermore", "moreover", "henceforth", "I would like to inquire"];

function escapeRe(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

const FORMAL_RES = FORMAL_WORDS.map((w) => ({
  word: w,
  re: new RegExp(`(?<![\\p{L}\\p{N}'])${escapeRe(w)}(?![\\p{L}\\p{N}'])`, "iu"),
}));

function dupes(ids: string[]): string[] {
  const seen = new Set<string>();
  const out = new Set<string>();
  for (const id of ids) {
    if (seen.has(id)) out.add(id);
    seen.add(id);
  }
  return [...out];
}

/**
 * Valida a consistência do conteúdo. Retorna a lista de violações (vazia = ok).
 * `fileNames` (opcional) mapeia cada lição ao nome do arquivo (sem .json) de onde veio.
 */
export function validateContent(
  tracks: Track[],
  lessons: Lesson[],
  fileNames?: Map<Lesson, string>,
): string[] {
  const v: string[] = [];

  // --- Regra 1/7: trilhas
  for (const id of dupes(tracks.map((t) => t.id))) v.push(`track ${id}: duplicate track id`);
  for (const t of tracks) {
    if (!/^#[0-9A-F]{6}$/.test(t.color)) v.push(`track ${t.id}: invalid color '${t.color}'`);
    if (t.emoji.trim() === "") v.push(`track ${t.id}: empty emoji`);
  }
  const trackIds = new Set(tracks.map((t) => t.id));

  // --- Regra 1: ids de lição globais
  for (const id of dupes(lessons.map((l) => l.id))) v.push(`${id}: duplicate lesson id`);

  // --- Regra 2: trackId, order contíguo, nome do arquivo
  const byTrack = new Map<string, Lesson[]>();
  for (const l of lessons) {
    if (!trackIds.has(l.trackId)) v.push(`${l.id}: unknown trackId '${l.trackId}'`);
    const arr = byTrack.get(l.trackId) ?? [];
    arr.push(l);
    byTrack.set(l.trackId, arr);
    const file = fileNames?.get(l);
    if (file !== undefined && file !== l.id) v.push(`${l.id}: file name '${file}.json' does not match lesson id`);
  }
  for (const [trackId, ls] of byTrack) {
    const orders = ls.map((l) => l.order).sort((a, b) => a - b);
    const ok = orders.every((o, i) => o === i + 1);
    if (!ok) v.push(`track ${trackId}: lesson order must be contiguous 1..${ls.length}, got [${orders.join(", ")}]`);
  }

  for (const l of lessons) validateLesson(l, v);
  return v;
}

function validateLesson(l: Lesson, v: string[]): void {
  const id = l.id;

  // --- Regra 3
  if (l.speakingEnabled && l.level < 2) v.push(`${id}: speakingEnabled requires level >= 2`);

  // --- Regra 1: ids internos únicos
  for (const d of dupes(l.vocab.map((x) => x.id))) v.push(`${id}: duplicate vocab id '${d}'`);
  for (const d of dupes(l.dialogue.nodes.map((n) => n.id))) v.push(`${id}: duplicate node id '${d}'`);
  const allChoices = l.dialogue.nodes.flatMap((n) => n.choices);
  for (const d of dupes(allChoices.map((c) => c.id))) v.push(`${id}: duplicate choice id '${d}'`);
  for (const d of dupes(l.quiz.map((q) => q.id))) v.push(`${id}: duplicate question id '${d}'`);

  // --- Regra 7: emoji do vocabulário
  for (const x of l.vocab) {
    if (x.emoji.trim() === "") v.push(`${id}: vocab ${x.id} has empty emoji`);
  }

  // --- Regra 4: diálogo
  const nodes = new Map(l.dialogue.nodes.map((n) => [n.id, n]));
  if (l.dialogue.nodes.length < 3 || l.dialogue.nodes.length > 5) {
    v.push(`${id}: dialogue must have 3-5 nodes, has ${l.dialogue.nodes.length}`);
  }
  if (!nodes.has(l.dialogue.startNodeId)) {
    v.push(`${id}: startNodeId '${l.dialogue.startNodeId}' does not exist`);
  }
  for (const n of l.dialogue.nodes) {
    if (n.choices.length < 2 || n.choices.length > 3) {
      v.push(`${id}: node ${n.id} must have 2-3 choices, has ${n.choices.length}`);
    }
    const correct = n.choices.filter((c) => c.correct);
    if (correct.length !== 1) v.push(`${id}: node ${n.id} must have exactly 1 correct choice, has ${correct.length}`);
    for (const c of n.choices) {
      if (c.next !== "END" && !nodes.has(c.next)) {
        v.push(`${id}: choice ${c.id} next '${c.next}' is not a node or END`);
      }
      if (!c.correct && c.next !== n.id) {
        v.push(`${id}: wrong choice ${c.id} must have next equal to its own node '${n.id}'`);
      }
    }
  }
  // alcançabilidade (qualquer aresta)
  const reach = new Set<string>();
  const stack = nodes.has(l.dialogue.startNodeId) ? [l.dialogue.startNodeId] : [];
  while (stack.length > 0) {
    const cur = stack.pop()!;
    if (reach.has(cur)) continue;
    reach.add(cur);
    for (const c of nodes.get(cur)?.choices ?? []) {
      if (c.next !== "END" && nodes.has(c.next)) stack.push(c.next);
    }
  }
  for (const n of l.dialogue.nodes) {
    if (!reach.has(n.id)) v.push(`${id}: node ${n.id} is unreachable from startNodeId`);
  }
  // caminho só de escolhas corretas chega a END sem ciclo
  if (nodes.has(l.dialogue.startNodeId)) {
    const visited = new Set<string>();
    let cur: string = l.dialogue.startNodeId;
    for (;;) {
      if (visited.has(cur)) {
        v.push(`${id}: correct path has a cycle at node ${cur}`);
        break;
      }
      visited.add(cur);
      const node = nodes.get(cur);
      const next = node?.choices.find((c) => c.correct)?.next;
      if (next === undefined) {
        v.push(`${id}: correct path is broken at node ${cur}`);
        break;
      }
      if (next === "END") break;
      if (!nodes.has(next)) break; // já reportado
      cur = next;
    }
  }

  // --- Regra 5: quiz
  const termById = new Map(l.vocab.map((x) => [x.id, x.term]));
  const terms = new Set(l.vocab.map((x) => x.term));
  if (l.quiz.length < 4 || l.quiz.length > 6) v.push(`${id}: quiz must have 4-6 questions, has ${l.quiz.length}`);
  for (const q of l.quiz) {
    const tag = `${id}: quiz ${q.id}`;
    if (!termById.has(q.vocabId)) v.push(`${tag} vocabId '${q.vocabId}' not in lesson vocab`);
    if (q.options.length < 2 || q.options.length > 4) v.push(`${tag} must have 2-4 options, has ${q.options.length}`);
    if (new Set(q.options).size !== q.options.length) v.push(`${tag} has duplicate options`);
    if (!q.options.includes(q.answer)) v.push(`${tag} answer '${q.answer}' not in options`);
    const expectedTerm = termById.get(q.vocabId);
    switch (q.type) {
      case "image_to_word":
      case "fill_blank":
        for (const o of q.options) {
          if (!terms.has(o)) v.push(`${tag} option '${o}' is not a vocab term`);
        }
        if (expectedTerm !== undefined && q.answer !== expectedTerm) {
          v.push(`${tag} answer '${q.answer}' must be the term '${expectedTerm}' of vocabId '${q.vocabId}'`);
        }
        if (q.type === "fill_blank") {
          const blanks = q.prompt.split("___").length - 1;
          if (blanks !== 1) v.push(`${tag} fill_blank prompt must contain exactly one '___', has ${blanks}`);
        }
        break;
      case "audio_to_image":
        for (const o of q.options) {
          if (!termById.has(o)) v.push(`${tag} option '${o}' is not a vocabId`);
        }
        if (q.answer !== q.vocabId) v.push(`${tag} answer '${q.answer}' must equal vocabId '${q.vocabId}'`);
        break;
    }
  }
  // cada vocab é usado no quiz ou aparece no diálogo
  const dialogueTexts = l.dialogue.nodes.flatMap((n) => [
    n.text,
    ...n.choices.filter((c) => c.correct).map((c) => c.text),
  ]).map((s) => s.toLowerCase());
  const quizVocab = new Set(l.quiz.map((q) => q.vocabId));
  for (const x of l.vocab) {
    const inDialogue = dialogueTexts.some((t) => t.includes(x.term.toLowerCase()));
    if (!quizVocab.has(x.id) && !inDialogue) {
      v.push(`${id}: vocab '${x.term}' is not used in quiz or dialogue`);
    }
  }

  // --- Regra 6: informalidade
  const check = (where: string, text: string): void => {
    for (const { word, re } of FORMAL_RES) {
      if (re.test(text)) v.push(`${id}: ${where} contains formal word '${word}'`);
    }
  };
  for (const x of l.vocab) check(`vocab ${x.id} example`, x.example);
  for (const n of l.dialogue.nodes) {
    check(`node ${n.id} text`, n.text);
    for (const c of n.choices) if (c.correct) check(`choice ${c.id} text`, c.text);
  }
}
