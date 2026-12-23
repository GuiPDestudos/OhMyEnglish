import fp from "fastify-plugin";
import jwt from "@fastify/jwt";
import type { FastifyReply, FastifyRequest } from "fastify";
import { ApiError } from "../errors.js";
import type { UsersRepo } from "../users/repo.js";

declare module "@fastify/jwt" {
  interface FastifyJWT {
    payload: { sub: number };
    user: { sub: number };
  }
}

declare module "fastify" {
  interface FastifyInstance {
    authenticate: (request: FastifyRequest, reply: FastifyReply) => Promise<void>;
  }
}

export interface AuthPluginOptions {
  jwtSecret: string;
  users: UsersRepo;
}

export const JWT_ISSUER = "ohmyenglish";
export const JWT_AUDIENCE = "ohmyenglish-app";

const unauthorized = () => new ApiError(401, "UNAUTHORIZED", "Sessão inválida ou expirada. Entre de novo.");

export const authPlugin = fp<AuthPluginOptions>(async (app, opts) => {
  await app.register(jwt, {
    secret: opts.jwtSecret,
    sign: { expiresIn: "7d", algorithm: "HS256", iss: JWT_ISSUER, aud: JWT_AUDIENCE },
    verify: {
      algorithms: ["HS256"],
      allowedIss: JWT_ISSUER,
      allowedAud: JWT_AUDIENCE,
      requiredClaims: ["iss", "aud", "exp"],
    },
  });

  app.decorate("authenticate", async (request: FastifyRequest) => {
    try {
      await request.jwtVerify();
    } catch {
      throw unauthorized();
    }
    const sub = request.user?.sub;
    if (typeof sub !== "number" || !opts.users.findById(sub)) throw unauthorized();
  });
});
