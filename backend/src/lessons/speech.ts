// Correção de fala. A MESMA regra existe no app (speech_grader.dart); os vetores em
// test/fixtures/speech-vectors.json são o contrato entre os dois.

export interface SpeechGrade {
  exact: boolean;
  close: boolean;
  score: number;
  bestAnswer: string;
  words: { text: string; ok: boolean }[];
  extras: string[];
}

const WILDCARD = "*";
const WILDCARD_MARK = "{*}";
const WILDCARD_MAX = 3;
const CLOSE_SCORE = 0.6;
const FREE_EXTRAS = new Set(["please", "well", "so", "okay", "yes", "sure", "just", "actually"]);
const FILLERS = new Set(["um", "uh", "uhm", "er", "hmm", "ah", "oh"]);

const NO_APOSTROPHE: Record<string, string> = {
  im: "i am", dont: "do not", doesnt: "does not", didnt: "did not", isnt: "is not", arent: "are not",
  wasnt: "was not", havent: "have not", hasnt: "has not", couldnt: "could not", wouldnt: "would not",
  shouldnt: "should not", ive: "i have", youre: "you are", theyre: "they are", thats: "that is", whats: "what is",
};
const SPOKEN: Record<string, string> = {
  gonna: "going to", wanna: "want to", gotta: "got to", kinda: "kind of", lemme: "let me", gimme: "give me",
  yeah: "yes", yep: "yes", yup: "yes", nope: "no", nah: "no", ok: "okay", cause: "because", cuz: "because",
};
const NUMBERS = [
  "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
  "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty",
];
const TENS: Record<string, string> = {
  "30": "thirty", "40": "forty", "50": "fifty", "60": "sixty", "70": "seventy", "80": "eighty", "90": "ninety",
};
const NUMBER_WORDS: Record<string, string> = { ...Object.fromEntries(NUMBERS.map((w, i) => [String(i), w])), ...TENS };

// hasOwn: "constructor" e afins não podem sair do protótipo.
const lookup = (map: Record<string, string>, key: string): string | undefined =>
  Object.hasOwn(map, key) ? map[key] : undefined;

export function tokenize(text: string): string[] {
  const s = text
    .toLowerCase()
    .replace(/[‘’ʼ]/g, "'")
    .replace(/\b(?:can't|cannot|cant)\b/g, "can not")
    .replace(/\b(?:won't|wont)\b/g, "will not")
    .replace(/\b(?:let's|lets)\b/g, "let us")
    .replace(/n't\b/g, " not")
    .replace(/'m\b/g, " am")
    .replace(/'re\b/g, " are")
    .replace(/'ll\b/g, " will")
    .replace(/'ve\b/g, " have")
    .replace(/'d\b/g, " would")
    .replace(/\b(it|he|she|that|what|where|who|how|there|here|when)'s\b/g, "$1 is")
    .replace(/'/g, "")
    .replace(/[^a-z0-9]+/g, " ");
  return s
    .split(" ")
    .filter((t) => t !== "")
    .flatMap((t) => (lookup(NO_APOSTROPHE, t) ?? lookup(SPOKEN, t) ?? lookup(NUMBER_WORDS, t) ?? t).split(" "))
    .filter((t) => !FILLERS.has(t));
}

interface Answer {
  text: string;
  tokens: string[];
  /** Palavras exibíveis; `from..to` é a fatia de `tokens` de cada uma. */
  words: { text: string; from: number; to: number }[];
}

function parseAnswer(text: string): Answer {
  const tokens: string[] = [];
  const words: Answer["words"] = [];
  for (const word of text.split(/\s+/).filter((w) => w !== "")) {
    const from = tokens.length;
    word.split(WILDCARD_MARK).forEach((piece, i) => {
      if (i > 0) tokens.push(WILDCARD);
      tokens.push(...tokenize(piece));
    });
    words.push({ text: word.replaceAll(WILDCARD_MARK, "…"), from, to: tokens.length });
  }
  return { text, tokens, words };
}

interface Alignment {
  distance: number;
  matched: boolean[];
  extras: string[];
}

/** Distância de edição por palavras, com curinga e cortesias de graça. */
function align(expected: string[], heard: string[]): Alignment {
  if (expected.join("") === heard.join("")) {
    return { distance: 0, matched: expected.map(() => true), extras: [] };
  }
  const extraCost = (t: string) => (FREE_EXTRAS.has(t) ? 0 : 1);
  // cost[i][j]: menor custo para alinhar os i primeiros esperados aos j primeiros ouvidos.
  // step[i][j]: [esperados, ouvidos] consumidos no último passo.
  const cost: number[][] = [];
  const step: [number, number][][] = [];
  for (let i = 0; i <= expected.length; i++) {
    cost.push([]);
    step.push([]);
    for (let j = 0; j <= heard.length; j++) {
      let best = i === 0 && j === 0 ? 0 : Infinity;
      let from: [number, number] = [0, 0];
      const consider = (di: number, dj: number, extra: number) => {
        const c = cost[i - di]![j - dj]! + extra;
        if (c < best) {
          best = c;
          from = [di, dj];
        }
      };
      const want = expected[i - 1];
      if (i > 0 && j > 0 && want !== WILDCARD) consider(1, 1, want === heard[j - 1] ? 0 : 1);
      // "backend" e "back end" valem o mesmo.
      if (i > 0 && j > 1 && want === heard[j - 2]! + heard[j - 1]!) consider(1, 2, 0);
      if (i > 1 && j > 0 && expected[i - 2]! + want! === heard[j - 1]) consider(2, 1, 0);
      if (i > 0) consider(1, 0, 1);
      if (j > 0) consider(0, 1, extraCost(heard[j - 1]!));
      // Por último: no empate, preferimos apontar o curinga como faltando, não a palavra antes dele.
      if (i > 0 && want === WILDCARD) {
        for (let k = 1; k <= Math.min(WILDCARD_MAX, j); k++) consider(1, k, 0);
      }
      cost[i]!.push(best);
      step[i]!.push(from);
    }
  }
  const matched = expected.map(() => false);
  const extras: string[] = [];
  let i = expected.length;
  let j = heard.length;
  while (i > 0 || j > 0) {
    const [di, dj] = step[i]![j]!;
    if (di === 2) matched[i - 1] = matched[i - 2] = true;
    else if (di === 1 && dj > 0) matched[i - 1] = dj > 1 || expected[i - 1] === WILDCARD || expected[i - 1] === heard[j - 1];
    else if (di === 0 && extraCost(heard[j - 1]!) > 0) extras.unshift(heard[j - 1]!);
    i -= di;
    j -= dj;
  }
  return { distance: cost[expected.length]![heard.length]!, matched, extras };
}

/** Compara o que o aluno disse com as respostas aceitas e escolhe a mais próxima. */
export function gradeSpeech(heard: string, answers: readonly string[]): SpeechGrade {
  const said = tokenize(heard);
  let best: { answer: Answer; alignment: Alignment; ratio: number } | undefined;
  for (const text of answers) {
    const answer = parseAnswer(text);
    const n = answer.tokens.length;
    const alignment = align(answer.tokens, said);
    const ratio = n > 0 ? alignment.distance / n : Infinity;
    // Sem nada ouvido vale a primeira resposta.
    if (!best || (said.length > 0 && ratio < best.ratio)) best = { answer, alignment, ratio };
    if (said.length === 0 || best.ratio === 0) break;
  }
  const answered = best !== undefined && said.length > 0;
  const exact = answered && best!.ratio === 0;
  const score = answered ? Math.max(0, 1 - best!.ratio) : 0;
  return {
    exact,
    close: !exact && score >= CLOSE_SCORE,
    score,
    bestAnswer: best?.answer.text ?? "",
    words: (best?.answer.words ?? []).map((w) => ({
      text: w.text,
      ok: said.length > 0 ? best!.alignment.matched.slice(w.from, w.to).every(Boolean) : w.from === w.to,
    })),
    extras: answered ? best!.alignment.extras : [],
  };
}
