import { randomBytes } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";

export interface Config {
  port: number;
  host: string;
  dbPath: string;
  jwtSecret: string;
  /** Origens CORS permitidas; vazio = CORS desligado (o app é só mobile). */
  corsOrigins: string[];
}

const MIN_SECRET_LENGTH = 32;
const newSecret = (): string => randomBytes(48).toString("base64url");

function resolveJwtSecret(env: NodeJS.ProcessEnv, dbPath: string): string {
  const fromEnv = env.JWT_SECRET;
  if (fromEnv) {
    if (fromEnv.length < MIN_SECRET_LENGTH) {
      throw new Error(`JWT_SECRET deve ter pelo menos ${MIN_SECRET_LENGTH} caracteres`);
    }
    return fromEnv;
  }
  if (env.NODE_ENV === "production") throw new Error("JWT_SECRET é obrigatório em produção");
  if (dbPath === ":memory:") return newSecret();

  // Desenvolvimento: segredo aleatório persistido ao lado do banco (0600), reutilizado nas próximas subidas.
  const file = path.join(path.dirname(path.resolve(dbPath)), ".jwt-secret");
  if (existsSync(file)) {
    const saved = readFileSync(file, "utf8").trim();
    if (saved.length >= MIN_SECRET_LENGTH) return saved;
  }
  const secret = newSecret();
  mkdirSync(path.dirname(file), { recursive: true });
  writeFileSync(file, secret + "\n", { mode: 0o600 });
  return secret;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const port = Number(env.PORT ?? 3000);
  if (!Number.isInteger(port) || port <= 0 || port > 65535) {
    throw new Error(`PORT inválida: ${env.PORT}`);
  }
  const dbPath = env.DB_PATH ?? "./data/ohmyenglish.db";
  const corsOrigins = (env.CORS_ORIGINS ?? "")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);
  return {
    port,
    host: env.HOST || "127.0.0.1",
    dbPath,
    jwtSecret: resolveJwtSecret(env, dbPath),
    corsOrigins,
  };
}
