import type { FastifyError, FastifyReply, FastifyRequest } from "fastify";
import { ZodError } from "zod";

export class ApiError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
  ) {
    super(message);
    this.name = "ApiError";
  }
}

export interface ErrorBody {
  error: { code: string; message: string };
}

const body = (code: string, message: string): ErrorBody => ({ error: { code, message } });

export function errorHandler(
  err: FastifyError | Error,
  req: FastifyRequest,
  reply: FastifyReply,
): void {
  if (err instanceof ApiError) {
    void reply.status(err.status).send(body(err.code, err.message));
    return;
  }
  if (err instanceof ZodError) {
    void reply.status(400).send(body("VALIDATION_ERROR", "Dados inválidos. Confira os campos e tente de novo."));
    return;
  }
  const status = (err as FastifyError).statusCode;
  if (status === 429) {
    void reply.status(429).send(body("RATE_LIMITED", "Muitas tentativas. Aguarde um minuto e tente de novo."));
    return;
  }
  if (typeof status === "number" && status >= 400 && status < 500) {
    void reply.status(400).send(body("VALIDATION_ERROR", "Requisição inválida."));
    return;
  }
  req.log.error({ err }, "unhandled error");
  void reply.status(500).send(body("INTERNAL", "Algo deu errado no servidor. Tente de novo."));
}

export function notFoundHandler(_req: FastifyRequest, reply: FastifyReply): void {
  void reply.status(404).send(body("NOT_FOUND", "Recurso não encontrado."));
}
