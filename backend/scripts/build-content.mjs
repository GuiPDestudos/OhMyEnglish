#!/usr/bin/env node
// Monta backend/content/lessons/*.json a partir da fonte compacta em backend/content-src/.
//   node scripts/build-content.mjs --check [trilha]   só valida a fonte
//   node scripts/build-content.mjs                    valida e grava
import { existsSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const TRACKS = ["basics", "tech", "work", "study", "travel"];
const PER_UNIT = 10;
const MAX_ANSWERS = 60;

/** Embaralha de forma determinística (mesma semente, mesma ordem). */
export function shuffled(list, seed) {
  let h = 2166136261;
  for (const ch of seed) h = Math.imul(h ^ ch.codePointAt(0), 16777619) >>> 0;
  const rand = () => {
    h = (h + 0x6d2b79f5) >>> 0;
    let t = Math.imul(h ^ (h >>> 15), 1 | h);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const out = [...list];
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

/** "(Hi,) I [need|want] a room" -> todas as variantes. `()` opcional, `[a|b]` alternativas; sem aninhar. */
export function expandAnswer(pattern) {
  const parts = pattern.split(/(\([^()]*\)|\[[^[\]]*\])/).filter((p) => p !== "");
  let out = [""];
  for (const p of parts) {
    const options = p.startsWith("(") ? [p.slice(1, -1), ""] : p.startsWith("[") ? p.slice(1, -1).split("|") : [p];
    out = out.flatMap((prefix) => options.map((o) => prefix + o));
  }
  const clean = out.map((s) => {
    const t = s.replace(/\s+/g, " ").replace(/\s+([,.!?])/g, "$1").replace(/^[\s,]+/, "").trim();
    // Maiúscula no começo de cada frase: a primeira variante é mostrada como resposta-modelo.
    return t.replace(/(^|[.!?]\s+)([a-z])/g, (_, before, ch) => before + ch.toUpperCase());
  });
  return [...new Set(clean)];
}

const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const termRe = (term) => new RegExp(`(?<![\\p{L}\\p{N}])${escapeRe(term)}(?![\\p{L}\\p{N}])`, "giu");

export function buildLesson(trackId, src) {
  const id = `${trackId}-${String(src.order).padStart(2, "0")}`;
  const vocab = src.vocab.map(([term, meaningPt, emoji, imageQuery, example], i) => ({
    id: `v${i + 1}`, term, meaningPt, emoji, imageQuery, example,
  }));
  const conversation = src.kind === "conversation";
  const base = {
    id, trackId, order: src.order, title: src.title, level: src.level,
    kind: conversation ? "conversation" : "standard",
    speakingEnabled: conversation || src.level >= 2,
    vocab,
  };
  const scene = { characterName: src.scene[0], characterEmoji: src.scene[1], settingPt: src.scene[2] };
  if (conversation) {
    return {
      ...base,
      conversation: {
        ...scene,
        turns: src.turns.map((t, i) => ({
          id: `t${i + 1}`, text: t.text, translationPt: t.pt, goalPt: t.goalPt, hint: t.hint,
          answers: [...new Set(t.answers.flatMap(expandAnswer))], feedbackPt: t.feedbackPt,
        })),
      },
    };
  }
  const nodes = src.turns.map((t, i) => {
    const nid = `n${i + 1}`;
    const next = i === src.turns.length - 1 ? "END" : `n${i + 2}`;
    const raw = [
      { text: t.ok[0], correct: true, feedbackPt: t.ok[1], next },
      ...t.bad.map(([text, feedbackPt]) => ({ text, correct: false, feedbackPt, next: nid })),
    ];
    return {
      id: nid, text: t.text, translationPt: t.pt,
      choices: shuffled(raw, `${id}/${nid}`).map((c, k) => ({ id: `${nid}c${k + 1}`, ...c })),
    };
  });
  // Seis questões: cada palavra aparece uma vez, duas de cada tipo.
  const types = ["image_to_word", "audio_to_image", "fill_blank", "image_to_word", "audio_to_image", "fill_blank"];
  const quiz = shuffled(vocab, `${id}/quiz`).map((v, i) => {
    const type = types[i];
    const others = shuffled(vocab.filter((o) => o !== v), `${id}/${v.id}`).slice(0, 3);
    const opts = shuffled([v, ...others], `${id}/${v.id}/options`);
    const byId = type === "audio_to_image";
    const prompt =
      type === "image_to_word" ? "Which one matches the picture?"
      : byId ? "Listen, then tap the right picture."
      // O significado em português desfaz a ambiguidade entre palavras que caberiam na frase.
      : `${v.example.replace(termRe(v.term), "___")} (${v.meaningPt})`;
    return {
      id: `q${i + 1}`, type, vocabId: v.id, prompt,
      options: opts.map((o) => (byId ? o.id : o.term)), answer: byId ? v.id : v.term,
    };
  });
  return { ...base, dialogue: { ...scene, startNodeId: "n1", nodes }, quiz };
}

const str = (x) => typeof x === "string" && x.trim() !== "";

/** Problemas de uma aula-fonte (lista vazia = ok). */
export function checkSource(src) {
  const e = [];
  if (!str(src.title)) e.push("título vazio");
  if (![1, 2, 3].includes(src.level)) e.push("level deve ser 1, 2 ou 3");
  const slot = src.order % PER_UNIT;
  const mustTalk = slot === 9 || slot === 0;
  if (mustTalk !== (src.kind === "conversation")) e.push(`ordem ${src.order} ${mustTalk ? "deve" : "não pode"} ser conversation`);
  if (!Array.isArray(src.scene) || src.scene.length !== 3 || !src.scene.every(str)) e.push("scene deve ser [nome, emoji, cenário em pt]");
  if (!Array.isArray(src.vocab) || src.vocab.length !== 6) return [...e, "vocab deve ter 6 itens"];
  for (const v of src.vocab) {
    if (!Array.isArray(v) || v.length !== 5 || !v.every(str)) { e.push(`vocab inválido: ${JSON.stringify(v)}`); continue; }
    const hits = v[4].match(termRe(v[0]))?.length ?? 0;
    if (hits !== 1) e.push(`o exemplo de "${v[0]}" deve conter o termo exatamente 1 vez (tem ${hits})`);
    if (v[4].includes("___")) e.push(`exemplo de "${v[0]}" contém ___`);
  }
  if (new Set(src.vocab.map((v) => v[2])).size !== 6) e.push("emojis repetidos na aula");
  if (new Set(src.vocab.map((v) => String(v[0]).toLowerCase())).size !== 6) e.push("termos repetidos na aula");
  const turns = Array.isArray(src.turns) ? src.turns : [];
  if (src.kind === "conversation") {
    if (turns.length !== 5) e.push("conversation deve ter 5 turns");
    turns.forEach((t, i) => {
      const at = `turn ${i + 1}`;
      for (const k of ["text", "pt", "goalPt", "hint", "feedbackPt"]) if (!str(t[k])) e.push(`${at}: ${k} vazio`);
      if (!Array.isArray(t.answers) || t.answers.length < 3 || !t.answers.every(str)) { e.push(`${at}: pelo menos 3 answers`); return; }
      const all = t.answers.flatMap(expandAnswer);
      if (all.length > MAX_ANSWERS) e.push(`${at}: ${all.length} variantes (máx. ${MAX_ANSWERS})`);
      for (const a of all) {
        if (/[0-9$%:]/.test(a)) e.push(`${at}: sem algarismos nas answers: "${a}"`);
        if (/[()[\]|]/.test(a)) e.push(`${at}: colchetes/parênteses mal formados: "${a}"`);
        if (/[{}]/.test(a.replaceAll("{*}", ""))) e.push(`${at}: só {*} é permitido: "${a}"`);
        if (a.replaceAll("{*}", "").replace(/[^a-z]/gi, "").length < 2) e.push(`${at}: answer aberta demais: "${a}"`);
        if (a.length > 120) e.push(`${at}: answer longa demais`);
      }
    });
  } else {
    if (turns.length < 3 || turns.length > 5) e.push("a aula deve ter 3 a 5 turns");
    turns.forEach((t, i) => {
      const at = `turn ${i + 1}`;
      if (!str(t.text) || !str(t.pt)) e.push(`${at}: text/pt vazio`);
      const pair = (p) => Array.isArray(p) && p.length === 2 && p.every(str);
      if (!pair(t.ok)) e.push(`${at}: ok deve ser [texto, feedback]`);
      if (!Array.isArray(t.bad) || t.bad.length !== 2 || !t.bad.every(pair)) e.push(`${at}: bad deve ter 2 pares [texto, feedback]`);
      else if (pair(t.ok) && new Set([t.ok[0], ...t.bad.map((b) => b[0])]).size !== 3) e.push(`${at}: opções repetidas`);
    });
  }
  return e;
}

const readJson = (f) => JSON.parse(readFileSync(f, "utf8"));

/** Lê, valida e monta uma trilha. Aulas da v1 (sem fonte) contam para a checagem de repetição. */
export function buildTrack(trackId, root = ROOT) {
  const errors = [];
  const lessons = [];
  const titles = new Map();
  const terms = new Map();
  const claim = (map, key, where, what) => {
    const k = key.trim().toLowerCase();
    if (map.has(k)) errors.push(`${where}: ${what} "${key}" repetido (já em ${map.get(k)})`);
    else map.set(k, where);
  };
  for (const n of ["01", "02"]) {
    const f = path.join(root, "content", "lessons", `${trackId}-${n}.json`);
    if (!existsSync(f)) continue;
    const l = readJson(f);
    claim(titles, l.title, l.id, "título");
    for (const v of l.vocab) claim(terms, v.term, l.id, "termo");
  }
  const dir = path.join(root, "content-src", trackId);
  const orders = [];
  for (const f of existsSync(dir) ? readdirSync(dir).filter((x) => /^unit-\d+\.json$/.test(x)).sort() : []) {
    let list;
    try { list = readJson(path.join(dir, f)); } catch (err) { errors.push(`${trackId}/${f}: ${err.message}`); continue; }
    for (const src of list) {
      const where = `${trackId}/${f} aula ${src.order}`;
      orders.push(src.order);
      if (`unit-${Math.ceil(src.order / PER_UNIT)}.json` !== f) errors.push(`${where}: arquivo errado para a ordem`);
      const problems = checkSource(src);
      if (problems.length > 0) { errors.push(...problems.map((p) => `${where}: ${p}`)); continue; }
      claim(titles, src.title, where, "título");
      for (const v of src.vocab) claim(terms, v[0], where, "termo");
      lessons.push(buildLesson(trackId, src));
    }
  }
  for (let o = 3; o <= 50; o++) {
    const n = orders.filter((x) => x === o).length;
    if (n !== 1) errors.push(`${trackId}: ordem ${o} aparece ${n} vezes`);
  }
  return { lessons, errors };
}

function main() {
  const args = process.argv.slice(2);
  const check = args.includes("--check");
  const only = args.find((a) => !a.startsWith("--"));
  const built = (only ? [only] : TRACKS).map((t) => buildTrack(t));
  const errors = built.flatMap((b) => b.errors);
  if (errors.length > 0) {
    console.error(`${errors.length} problema(s):\n- ${errors.join("\n- ")}`);
    process.exit(1);
  }
  const lessons = built.flatMap((b) => b.lessons);
  if (!check) {
    for (const l of lessons) {
      writeFileSync(path.join(ROOT, "content", "lessons", `${l.id}.json`), `${JSON.stringify(l, null, 2)}\n`);
    }
  }
  console.log(`${lessons.length} aulas ${check ? "válidas" : "gravadas"}.`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
