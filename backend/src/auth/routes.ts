import bcrypt from "bcryptjs";
import type { FastifyInstance, onRequestHookHandler } from "fastify";
import { z } from "zod";
import type { Content } from "../content/loader.js";
import { ApiError } from "../errors.js";
import { effectiveStreak, localDate } from "../progress/streak.js";
import type { UsersRepo, UserRow } from "../users/repo.js";

const BCRYPT_COST = 10;
// Hash falso para igualar o tempo de resposta quando o e-mail não existe (evita enumeração por tempo).
const DUMMY_HASH = bcrypt.hashSync("ohmyenglish-dummy", BCRYPT_COST);

const emailSchema = z.string().trim().toLowerCase().pipe(z.email().max(254));

const RegisterSchema = z.object({
  name: z.string().trim().min(1).max(60),
  email: emailSchema,
  // bcrypt só usa os 72 primeiros bytes: recusamos acima disso em vez de truncar em silêncio.
  password: z.string().min(8).max(128).refine((p) => Buffer.byteLength(p, "utf8") <= 72),
});

const LoginSchema = z.object({
  email: emailSchema,
  password: z.string().min(1).max(128),
});

export const TzQuerySchema = z.object({
  tzOffsetMinutes: z.coerce.number().int().min(-720).max(840).default(0),
});

const PatchMeSchema = z
  .object({
    selectedTrackId: z.string().min(1).max(60).optional(),
    dailyGoal: z.union([z.literal(50), z.literal(100), z.literal(200)]).optional(),
  })
  .refine((b) => b.selectedTrackId !== undefined || b.dailyGoal !== undefined);

export interface AuthRoutesDeps {
  users: UsersRepo;
  content: Content;
}

export async function authRoutes(app: FastifyInstance, deps: AuthRoutesDeps): Promise<void> {
  const { users, content } = deps;

  const issue = (row: UserRow) => ({
    token: app.jwt.sign({ sub: row.id }),
    user: users.toPublic(row),
  });

  // Limite de 10 req/min por IP, compartilhado por todas as rotas /auth/*.
  await app.register(async (scope) => {
    scope.addHook(
      "onRequest",
      scope.rateLimit({ max: 10, timeWindow: "1 minute" }) as unknown as onRequestHookHandler,
    );

    scope.post("/auth/register", async (req, reply) => {
      const body = RegisterSchema.parse(req.body);
      if (users.findByEmail(body.email)) {
        throw new ApiError(409, "EMAIL_TAKEN", "Este e-mail já está cadastrado.");
      }
      const passwordHash = await bcrypt.hash(body.password, BCRYPT_COST);
      let row: UserRow;
      try {
        row = users.create({ name: body.name, email: body.email, passwordHash });
      } catch (e) {
        if ((e as { code?: string }).code === "SQLITE_CONSTRAINT_UNIQUE") {
          throw new ApiError(409, "EMAIL_TAKEN", "Este e-mail já está cadastrado.");
        }
        throw e;
      }
      return reply.status(201).send(issue(row));
    });

    scope.post("/auth/login", async (req) => {
      const body = LoginSchema.parse(req.body);
      const row = users.findByEmail(body.email);
      const ok = await bcrypt.compare(body.password, row?.password_hash ?? DUMMY_HASH);
      if (!row || !ok) throw new ApiError(401, "INVALID_CREDENTIALS", "E-mail ou senha incorretos.");
      return issue(row);
    });
  });

  app.get("/me", { preHandler: app.authenticate }, async (req) => {
    const { tzOffsetMinutes } = TzQuerySchema.parse(req.query);
    const row = users.findById(req.user.sub)!;
    const today = localDate(new Date(), tzOffsetMinutes);
    return { user: { ...users.toPublic(row), streak: effectiveStreak(row.last_active_date, today, row.streak) } };
  });

  app.patch("/me", { preHandler: app.authenticate }, async (req) => {
    const body = PatchMeSchema.parse(req.body);
    const { selectedTrackId, dailyGoal } = body;
    if (selectedTrackId !== undefined && !content.tracks.some((t) => t.id === selectedTrackId)) {
      throw new ApiError(400, "UNKNOWN_TRACK", "Trilha desconhecida.");
    }
    if (selectedTrackId !== undefined) users.setSelectedTrack(req.user.sub, selectedTrackId);
    if (dailyGoal !== undefined) users.setDailyGoal(req.user.sub, dailyGoal);
    return { user: users.toPublic(users.findById(req.user.sub)!) };
  });
}
