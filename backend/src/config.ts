export interface Config {
  port: number;
  dbPath: string;
  jwtSecret: string;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const port = Number(env.PORT ?? 3000);
  if (!Number.isInteger(port) || port <= 0 || port > 65535) {
    throw new Error(`PORT inválida: ${env.PORT}`);
  }
  let jwtSecret = env.JWT_SECRET;
  if (!jwtSecret) {
    if (env.NODE_ENV === "production") {
      throw new Error("JWT_SECRET é obrigatório em produção");
    }
    console.warn("[config] JWT_SECRET ausente: usando segredo de desenvolvimento (NÃO use em produção).");
    jwtSecret = "dev-secret-change-me";
  }
  return { port, dbPath: env.DB_PATH ?? "./data/ohmyenglish.db", jwtSecret };
}
