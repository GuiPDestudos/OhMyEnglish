/** Dia local do aluno (YYYY-MM-DD) = UTC + tzOffsetMinutes. */
export function localDate(nowUtc: Date, tzOffsetMinutes: number): string {
  return new Date(nowUtc.getTime() + tzOffsetMinutes * 60_000).toISOString().slice(0, 10);
}

function dayNumber(date: string): number {
  const [y, m, d] = date.split("-").map(Number);
  return Date.UTC(y!, m! - 1, d!) / 86_400_000;
}

/**
 * Mesmo dia: igual; dia seguinte: +1; salto maior: recomeça em 1.
 * Se `lastActive` estiver no futuro (aluno mudou de fuso para oeste), conta como o mesmo dia.
 */
export function nextStreak(lastActive: string | null, today: string, current: number): number {
  if (lastActive === null) return 1;
  const diff = dayNumber(today) - dayNumber(lastActive);
  if (diff <= 0) return Math.max(current, 1);
  if (diff === 1) return current + 1;
  return 1;
}
