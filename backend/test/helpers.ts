import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";

/** Aula comum mínima e válida da trilha fictícia "t1". Título e termos únicos por ordem. */
export function standardLesson(order: number) {
  const terms = ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot"].map((t) => `${t}${order}`);
  const id = `t1-${String(order).padStart(2, "0")}`;
  return {
    id,
    trackId: "t1",
    order,
    title: `Aula ${order}`,
    level: 1,
    speakingEnabled: false,
    vocab: terms.map((term, i) => ({
      id: `v${i + 1}`, term, meaningPt: `significado ${i + 1}`, emoji: "🙂",
      imageQuery: `photo of ${term}`, example: `Say ${term} to me.`,
    })),
    dialogue: {
      characterName: "Sam", characterEmoji: "🧑", settingPt: "Na rua", startNodeId: "n1",
      nodes: [1, 2, 3].map((n) => ({
        id: `n${n}`, text: `Hey, ${terms[5]}?`, translationPt: "tradução",
        choices: [
          { id: `n${n}c1`, text: "Yeah!", correct: true, feedbackPt: "Natural.", next: n === 3 ? "END" : `n${n + 1}` },
          { id: `n${n}c2`, text: "Nope.", correct: false, feedbackPt: "Não.", next: `n${n}` },
        ],
      })),
    },
    quiz: terms.slice(0, 5).map((term, i) => ({
      id: `q${i + 1}`, type: "image_to_word", vocabId: `v${i + 1}`, prompt: "What is this?",
      options: [term, terms[5]!], answer: term,
    })),
  };
}

/** Aula de conversação: 5 falas que aceitam "I have a reservation". */
export function conversationLesson(order: number) {
  const { dialogue: _d, quiz: _q, ...base } = standardLesson(order);
  return {
    ...base,
    kind: "conversation" as const,
    speakingEnabled: true,
    conversation: {
      characterName: "Sam", characterEmoji: "🧑", settingPt: "No hotel",
      turns: [1, 2, 3, 4, 5].map((n) => ({
        id: `t${n}`, text: "Do you have a reservation?", translationPt: "Tem reserva?",
        goalPt: "Diga que sim.", hint: "I have...",
        answers: ["I have a reservation", "Yes, I do"], feedbackPt: "Boa.",
      })),
    },
  };
}

/** Pasta de conteúdo temporária com 12 aulas em "t1"; a 2ª é de conversação. */
export function makeContentDir(): string {
  const dir = mkdtempSync(path.join(tmpdir(), "ome-content-"));
  mkdirSync(path.join(dir, "lessons"));
  writeFileSync(
    path.join(dir, "tracks.json"),
    JSON.stringify([
      { id: "t1", title: "Trilha", emoji: "💬", description: "desc", color: "#5B4BDB", units: [{ title: "Um" }, { title: "Dois" }] },
    ]),
  );
  for (let o = 1; o <= 12; o++) {
    const l = o === 2 ? conversationLesson(o) : standardLesson(o);
    writeFileSync(path.join(dir, "lessons", `${l.id}.json`), JSON.stringify(l));
  }
  return dir;
}
