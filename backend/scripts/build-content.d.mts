// Tipos do build-content.mjs, para os testes passarem no typecheck.
export const TRACKS: string[];
export function shuffled<T>(list: T[], seed: string): T[];
export function expandAnswer(pattern: string): string[];
export interface BuiltLesson {
  id: string;
  trackId: string;
  order: number;
  title: string;
  level: number;
  kind: "standard" | "conversation";
  speakingEnabled: boolean;
  vocab: { id: string; term: string; meaningPt: string; emoji: string; imageQuery: string; example: string }[];
  dialogue?: { nodes: { choices: { correct: boolean; next: string }[] }[] };
  quiz?: unknown[];
  conversation?: { turns: { answers: string[] }[] };
}
export function buildLesson(trackId: string, src: unknown): BuiltLesson;
export function checkSource(src: unknown): string[];
export function buildTrack(trackId: string, root?: string): { lessons: BuiltLesson[]; errors: string[] };
