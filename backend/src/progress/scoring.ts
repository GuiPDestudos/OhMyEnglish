export type Stars = 0 | 1 | 2 | 3;

export function starsFor(correct: number, total: number): Stars {
  if (total <= 0) return 0;
  const pct = correct / total;
  if (pct === 1) return 3;
  if (pct >= 0.8) return 2;
  if (pct >= 0.6) return 1;
  return 0;
}

/** Primeira conclusão com ≥1 estrela: cheio; repetições: um quinto (arredondado para baixo); 0 estrelas: nada. */
export function xpFor(correct: number, stars: number, firstCompletion: boolean): number {
  if (stars < 1) return 0;
  const full = correct * 10 + stars * 5;
  return firstCompletion ? full : Math.floor(full / 5);
}
