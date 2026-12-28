// A busca do Commons exige todas as palavras, então frases longas costumam dar zero resultados.

const words = (list: string): Set<string> => new Set(list.split(" "));

const SKIP = words(
  // artigos, preposições, conjunções e possessivos
  "a an the of on in at to with for from by into onto over under near about between through during without " +
    "behind beside above below against around after before off out up down and or but nor so yet while as " +
    "than because if my your his her its our their " +
    // genéricos que não ajudam a achar a imagem
    "person persons people someone man men woman women friend friends hand hands",
);
// Terminam em -ing mas não são o verbo da frase.
const ING_NOUNS = words("thing string spring morning evening building ceiling wedding clothing painting meeting");

/** As 2 primeiras palavras de conteúdo de `q`, ou undefined se não houver uma consulta diferente a tentar. */
export function fallbackQuery(q: string): string | undefined {
  const content = q.split(" ").filter((w) => {
    const base = w.toLowerCase().replace(/'s$/, "");
    if (base === "" || SKIP.has(base)) return false;
    return !(base.length > 4 && base.endsWith("ing") && !ING_NOUNS.has(base));
  });
  const shorter = content.slice(0, 2).join(" ");
  return shorter !== "" && shorter.toLowerCase() !== q.toLowerCase() ? shorter : undefined;
}
