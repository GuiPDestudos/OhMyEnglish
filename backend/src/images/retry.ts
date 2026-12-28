const DEFAULT_MS = 60_000;
const MAX_MS = 10 * 60_000;

/** `Retry-After` em segundos ou data HTTP -> milissegundos de pausa (padrão 60 s, teto 10 min). */
export function retryAfterMs(header: string | null, now: number): number {
  const value = header?.trim() ?? "";
  if (/^\d+$/.test(value)) return Math.min(Number(value) * 1000, MAX_MS);
  // Data HTTP começa pelo dia da semana; sem isso o Date.parse aceitaria coisas como "-5".
  const date = /^[A-Za-z]{3}/.test(value) ? Date.parse(value) : NaN;
  if (Number.isNaN(date)) return DEFAULT_MS;
  return Math.min(Math.max(date - now, 0), MAX_MS);
}
