import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  LessonSchema,
  TracksFileSchema,
  type Lesson,
  type Track,
} from "./schema.js";
import { validateContent } from "./validate.js";

export interface Content {
  tracks: Track[];
  lessons: Map<string, Lesson>;
  lessonsByTrack: Map<string, Lesson[]>;
}

export class ContentError extends Error {
  constructor(public readonly violations: string[]) {
    super(`Conteúdo inválido (${violations.length} violações):\n- ${violations.join("\n- ")}`);
    this.name = "ContentError";
  }
}

const BACKEND_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");

function readJson(file: string, violations: string[]): unknown {
  try {
    return JSON.parse(readFileSync(file, "utf8"));
  } catch (e) {
    violations.push(`${path.basename(file)}: cannot read JSON (${(e as Error).message})`);
    return undefined;
  }
}

/** Carrega trilhas e lições de `dir` (relativo à raiz do backend, se não for absoluto). */
export function loadContent(dir = "content"): Content {
  const root = path.isAbsolute(dir) ? dir : path.resolve(BACKEND_ROOT, dir);
  const violations: string[] = [];

  let tracks: Track[] = [];
  const rawTracks = readJson(path.join(root, "tracks.json"), violations);
  if (rawTracks !== undefined) {
    const parsed = TracksFileSchema.safeParse(rawTracks);
    if (parsed.success) tracks = parsed.data;
    else violations.push(...parsed.error.issues.map((i) => `tracks.json: ${i.path.join(".")} ${i.message}`));
  }

  const lessonList: Lesson[] = [];
  const fileNames = new Map<Lesson, string>();
  const lessonsDir = path.join(root, "lessons");
  for (const f of readdirSync(lessonsDir).filter((n) => n.endsWith(".json")).sort()) {
    const raw = readJson(path.join(lessonsDir, f), violations);
    if (raw === undefined) continue;
    const parsed = LessonSchema.safeParse(raw);
    if (!parsed.success) {
      violations.push(...parsed.error.issues.map((i) => `${f}: ${i.path.join(".")} ${i.message}`));
      continue;
    }
    lessonList.push(parsed.data);
    fileNames.set(parsed.data, f.replace(/\.json$/, ""));
  }

  violations.push(...validateContent(tracks, lessonList, fileNames));
  if (violations.length > 0) throw new ContentError(violations);

  const lessons = new Map<string, Lesson>();
  const lessonsByTrack = new Map<string, Lesson[]>();
  for (const l of lessonList) {
    lessons.set(l.id, l);
    const arr = lessonsByTrack.get(l.trackId) ?? [];
    arr.push(l);
    lessonsByTrack.set(l.trackId, arr);
  }
  for (const arr of lessonsByTrack.values()) arr.sort((a, b) => a.order - b.order);
  return { tracks, lessons, lessonsByTrack };
}
export { validateContent } from "./validate.js";
