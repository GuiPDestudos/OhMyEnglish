# OhMyEnglish Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App Flutter + back end Node local para ensino de inglês informal por imagem→som→conversa→quiz, custo zero.

**Architecture:** `backend/` é uma API Fastify (TypeScript) com SQLite, conteúdo de aulas em JSON validado por Zod, proxy/cache de imagens do Wikimedia Commons. `app/` é Flutter (Riverpod + go_router + dio), organizado por feature (`data/domain/presentation`); a lógica de aula é uma máquina de estados pura e testada, e TTS/STT ficam atrás de interfaces.

**Tech Stack:** Node 22, TypeScript, Fastify 5, Zod, better-sqlite3, @fastify/jwt, @fastify/rate-limit, @fastify/cors, bcryptjs, Vitest · Flutter 3.47 / Dart 3.12, flutter_riverpod 3, go_router, dio, flutter_secure_storage, cached_network_image, flutter_tts, speech_to_text.

**Spec:** `docs/superpowers/specs/2026-12-23-ohmyenglish-design.md`

## Global Constraints

- Custo zero: nenhuma dependência ou serviço pago; nenhuma chave de API obrigatória.
- Nenhuma imagem de conteúdo empacotada no app; imagens vêm de `GET /images`; fallback sempre = `emoji` + texto.
- Conteúdo em inglês informal do dia a dia; UI (botões, mensagens, erros) em **português do Brasil**.
- Formato de erro da API, sempre: `{"error":{"code":"UPPER_SNAKE","message":"texto pt-BR"}}`.
- Nenhum dado pessoal do desenvolvedor em User-Agent/headers: User-Agent do proxy = `OhMyEnglish/0.1 (educational, non-commercial)`.
- Estrelas: `pct == 1.0 → 3`, `pct >= 0.8 → 2`, `pct >= 0.6 → 1`, senão `0`.
- Commits pequenos por task; cada agente só faz `git add` nos arquivos do seu diretório (`backend/` ou `app/`).
- Alvos de toque ≥ 48dp; todo `Image`/ícone interativo com `Semantics`/`tooltip`; todo estado assíncrono com loading, erro (com "Tentar de novo") e vazio.

## Review Focus

1. **Imagem do Wikimedia não carrega / vem vazia / URL 404** → card mostra emoji + termo, aula segue. (Task 6 backend teste upstream-fail; Task 9 app widget test `WebImage` fallback.)
2. **Fuso horário na sequência de dias** (aula às 23h50 e 00h10) → sequência conta pelo dia local do aluno via `tzOffsetMinutes`. (Task 5 testes de streak.)
3. **Resposta falada com variação** ("I'm good" vs "im good." vs "I am good") → aceita. (Task 10 testes do `AnswerMatcher`.)
4. **Token expirado / API fora do ar no meio da aula** → 401 leva ao login sem crash; erro de rede mostra mensagem e "Tentar de novo"; resultado da aula não é perdido silenciosamente (botão reenviar). (Task 8 interceptor test; Task 11 widget test de falha no envio.)
5. **Conteúdo inconsistente** (quiz sobre palavra não ensinada, resposta fora das opções, nó de diálogo inalcançável, inglês formal) → teste de conteúdo falha. (Task 2.)

---

## Contrato da API (fonte única para backend e app)

Base: `http://localhost:3000` (emulador Android: `http://10.0.2.2:3000`). Todas as rotas exceto `/health`, `/auth/*` exigem `Authorization: Bearer <jwt>`.

| Método | Rota | Body | Resposta 2xx |
|---|---|---|---|
| GET | `/health` | – | `{status:"ok"}` |
| POST | `/auth/register` | `{name(1..60), email, password(8..128)}` | 201 `{token, user}` · 409 `EMAIL_TAKEN` · 400 `VALIDATION_ERROR` |
| POST | `/auth/login` | `{email, password}` | 200 `{token, user}` · 401 `INVALID_CREDENTIALS` |
| GET | `/me?tzOffsetMinutes=` (opcional, -720..840, default 0; `streak` efetiva: 0 se pulou um dia) | – | `{user}` |
| PATCH | `/me` | `{selectedTrackId}` | `{user}` · 400 `UNKNOWN_TRACK` |
| GET | `/tracks` | – | `{tracks: TrackSummary[]}` |
| GET | `/tracks/:trackId` | – | `{track: TrackSummary, lessons: LessonCard[]}` · 404 `NOT_FOUND` |
| GET | `/lessons/:lessonId` | – | `{lesson: Lesson}` · 404 · 403 `LESSON_LOCKED` |
| POST | `/lessons/:lessonId/complete` | `{answers: {[questionId]: string}, tzOffsetMinutes: int(-720..840)}` | `{result: LessonResult}` · 403 `LESSON_LOCKED` |
| GET | `/me/progress?tzOffsetMinutes=` (opcional, idem) | – | `{xp, streak, lessonsCompleted, tracks:[{trackId, completed, total}]}` |
| GET | `/images?q=` | q 1..80 chars | `{images: WebImage[]}` (pode ser vazio) |

Tipos:
```
User         {id:number, name, email, xp:number, streak:number, selectedTrackId:string|null}
TrackSummary {id, title, emoji, description, color:"#RRGGBB", lessonCount:number}
LessonCard   {id, title, order, level:1|2|3, locked:boolean, bestStars:0..3}
Vocab        {id, term, meaningPt, emoji, imageQuery, example}
Choice       {id, text, correct:boolean, feedbackPt, next:string}   // next = nodeId | "END"
DialogueNode {id, text, translationPt, choices: Choice[]}
Dialogue     {characterName, characterEmoji, settingPt, startNodeId, nodes: DialogueNode[]}
QuizQuestion {id, type:"image_to_word"|"audio_to_image"|"fill_blank", vocabId, prompt, options:string[], answer:string}
Lesson       {id, trackId, order, title, level, speakingEnabled:boolean, vocab:Vocab[], dialogue:Dialogue, quiz:QuizQuestion[]}
LessonResult {correct, total, stars, xpEarned, totalXp, streak, unlockedLessonId:string|null}
WebImage     {url, thumbUrl, title, author, license}
```
Regras de quiz: `image_to_word` → options são `term`s, answer é o `term` de `vocabId`. `audio_to_image` → options são `vocabId`s, answer = `vocabId`. `fill_blank` → `prompt` contém exatamente um `___`, options são `term`s, answer = term de `vocabId`.
Desbloqueio: lição `order==1` sempre livre; lição N livre se lição N-1 da mesma trilha tem `bestStars >= 1`.
XP: primeira conclusão com estrelas ≥1 → `correct*10 + stars*5`; repetição → `floor((correct*10 + stars*5)/5)` **somente se a última concessão de XP dessa lição para o usuário foi há mais de 20 horas** (`lesson_progress.last_xp_at`), senão 0; 0 estrelas → 0 XP.
Streak (dia local = `UTC now + tzOffsetMinutes`, formato `YYYY-MM-DD`): mesmo dia de `last_active_date` → igual; dia seguinte → +1; outro → 1. Só conta tentativa com ≥1 estrela.

---

## Parte A — Back end (`backend/`)

### Task 1: Esqueleto do servidor

**Files:** Create `backend/package.json`, `backend/tsconfig.json`, `backend/vitest.config.ts`, `backend/src/config.ts`, `backend/src/errors.ts`, `backend/src/app.ts`, `backend/src/server.ts`, `backend/test/health.test.ts`

**Interfaces — Produces:**
- `buildApp(opts: {dbPath: string; jwtSecret: string; fetchImpl?: typeof fetch; logger?: boolean}): Promise<FastifyInstance>` em `src/app.ts`
- `class ApiError extends Error {constructor(status:number, code:string, message:string)}` em `src/errors.ts`; error handler global converte `ApiError`, erros Zod (`VALIDATION_ERROR`, 400), 404 de rota (`NOT_FOUND`) e o resto (`INTERNAL`, 500, sem stack na resposta) para o formato de erro global.
- `loadConfig(env = process.env): {port:number; dbPath:string; jwtSecret:string}`: `PORT` default 3000; `DB_PATH` default `./data/ohmyenglish.db`; `JWT_SECRET` obrigatório se `NODE_ENV==="production"` (lança), senão default `"dev-secret-change-me"` com warning.
- scripts npm: `dev` (tsx watch src/server.ts), `start`, `build` (tsc), `test` (vitest run), `typecheck` (tsc --noEmit). ESM (`"type":"module"`).

- [ ] **Step 1:** `test/health.test.ts`: `buildApp({dbPath:":memory:", jwtSecret:"t"})`, `app.inject GET /health` → 200 `{status:"ok"}`; `GET /nope` → 404 e `body.error.code === "NOT_FOUND"`; `loadConfig({NODE_ENV:"production"})` lança.
- [ ] **Step 2:** `npm test` → FAIL.
- [ ] **Step 3:** Implementar; registrar `@fastify/cors` (origin true) e `@fastify/rate-limit` com `global:false`.
- [ ] **Step 4:** `npm test && npm run typecheck` → PASS.
- [ ] **Step 5:** Commit `feat(backend): fastify skeleton with error format`.

### Task 2: Conteúdo das aulas + testes de inconsistência

**Files:** Create `backend/src/content/schema.ts`, `backend/src/content/loader.ts`, `backend/content/tracks.json`, `backend/content/lessons/<lessonId>.json` (10 arquivos), `backend/test/content.test.ts`

**Interfaces — Produces:**
- Zod schemas `TrackSchema`, `LessonSchema` (tipos do contrato; `Track` no JSON = `TrackSummary` sem `lessonCount`).
- `loadContent(dir = "content"): Content` onde `Content = {tracks: Track[]; lessons: Map<string, Lesson>; lessonsByTrack: Map<string, Lesson[]>}` (ordenadas por `order`); lança `ContentError` com lista de todas as violações (não só a primeira).
- `validateContent(tracks, lessons): string[]` (lista de violações; vazio = ok) — usada pelo loader e pelo teste.

Trilhas (id · título · emoji · cor): `basics` · Básico do dia a dia · 💬 · #5B4BDB; `tech` · Engenharia da Computação · 💻 · #0EA5E9; `work` · Trabalho · 💼 · #F59E0B; `study` · Estudos · 🎓 · #10B981; `travel` · Viagens · ✈️ · #FF7A59.

Lições (id · título · level · speakingEnabled · vocab, 6 termos cada):
- `basics-01` Saying hi like a local · 1 · false · hey, what's up, how's it going, not much, see ya, take care
- `basics-02` Small talk & reactions · 2 · true · no way, for real, makes sense, my bad, no worries, sounds good
- `tech-01` Daily standup · 1 · false · blocker, PR, ship it, deploy, bug, heads up
- `tech-02` Debugging with a teammate · 2 · true · repro, works on my machine, stack trace, pair up, quick fix, root cause
- `work-01` First day at work · 1 · false · onboarding, coworker, ASAP, catch up, touch base, swamped
- `work-02` Meetings without stress · 2 · true · circle back, on the same page, quick question, wrap up, follow up, running late
- `study-01` Campus life · 1 · false · dorm, roommate, cram, due date, all-nighter, study group
- `study-02` Talking to your professor · 2 · true · office hours, extension, stuck on, assignment, feedback, grade
- `travel-01` At the airport · 1 · false · check in, carry-on, boarding pass, gate, layover, aisle seat
- `travel-02` Ordering food · 2 · true · to go, the check, I'll have, refill, tip, what do you recommend

Cada lição: diálogo com 3–5 nós, cada nó com 2–3 escolhas (uma correta natural/informal, as erradas formais demais ou fora de contexto, com `feedbackPt` explicando por quê); quiz com 5 questões misturando os 3 tipos. `imageQuery` em inglês concreto e fotografável (ex.: "airport boarding gate", não "gate"). `example` = frase informal curta usando o termo.

Regras de `validateContent` (cada uma vira teste):
1. IDs únicos: trilhas; lições (globais); vocab, nós, escolhas e questões dentro da lição.
2. `lesson.trackId` existe; `order` por trilha é 1..N contíguo; arquivo `<id>.json` tem `id` igual ao nome.
3. `speakingEnabled` só se `level >= 2`.
4. Diálogo: `startNodeId` existe; todo `next` é nó existente ou `"END"`; todo nó alcançável de `startNodeId`; todo nó tem exatamente 1 escolha `correct`; seguindo só escolhas corretas chega-se a `"END"` sem ciclo; escolhas erradas têm `next` igual ao próprio nó (aluno tenta de novo).
5. Quiz: 4–6 questões; `vocabId` existe na lição; `options` 2–4, únicas, contêm `answer`; regra de tipo do contrato; `fill_blank` com exatamente um `___`; todo vocab aparece em pelo menos um de: quiz ou diálogo (texto de algum nó ou escolha correta, case-insensitive).
6. Informalidade: nenhum `text` de escolha correta, `example` ou nó contém (case-insensitive, palavra inteira) `shall`, `whom`, `furthermore`, `moreover`, `henceforth`, `I would like to inquire`.
7. `color` casa `^#[0-9A-F]{6}$`; `emoji` não vazio em vocab e trilha.

- [ ] **Step 1:** `test/content.test.ts`: (a) `validateContent` do conteúdo real retorna `[]`; (b) para cada regra 1–7, um caso com fixture mínima quebrada em memória → violação que contém o id afetado (ex.: `"basics-01: quiz q3 answer 'heyy' not in options"`). Fixture base válida construída num helper `makeLesson()` no próprio teste.
- [ ] **Step 2:** `npm test` → FAIL.
- [ ] **Step 3:** Implementar schema, validador, loader; escrever os 11 JSONs.
- [ ] **Step 4:** `npm test` → PASS (todos os casos).
- [ ] **Step 5:** Commit `feat(backend): lesson content with consistency checks`.

### Task 3: Banco + autenticação

**Files:** Create `backend/src/db.ts`, `backend/src/auth/routes.ts`, `backend/src/auth/plugin.ts`, `backend/src/users/repo.ts`, `backend/test/auth.test.ts`

**Interfaces — Produces:**
- `openDb(path: string): Database` — aplica migrações idempotentes (tabela `schema_version`), `PRAGMA foreign_keys=ON`, `journal_mode=WAL` (exceto `:memory:`).
  - `users(id INTEGER PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL UNIQUE COLLATE NOCASE, password_hash TEXT NOT NULL, xp INTEGER NOT NULL DEFAULT 0 CHECK(xp>=0), streak INTEGER NOT NULL DEFAULT 0 CHECK(streak>=0), last_active_date TEXT, selected_track_id TEXT, created_at TEXT NOT NULL DEFAULT (datetime('now')))`
  - `lesson_progress(user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, lesson_id TEXT NOT NULL, best_stars INTEGER NOT NULL CHECK(best_stars BETWEEN 0 AND 3), best_correct INTEGER NOT NULL, attempts INTEGER NOT NULL, last_attempt_at TEXT NOT NULL, PRIMARY KEY(user_id, lesson_id))`
- `UsersRepo` com `create`, `findByEmail`, `findById`, `setSelectedTrack`, `toPublic(row): User`.
- Decorator `app.authenticate` (preHandler) → `request.user = {sub:number}`; 401 `UNAUTHORIZED` se token ausente/inválido/expirado, ou usuário não existe mais.
- JWT `expiresIn: "7d"`; bcryptjs custo 10; email normalizado `trim().toLowerCase()`; rate limit 10 req/min por IP em `/auth/*`.

- [ ] **Step 1:** Testes: registrar → 201 com token e user sem `password_hash`; email duplicado com caixa diferente (`A@x.com` vs `a@x.com`) → 409 `EMAIL_TAKEN`; senha de 7 chars → 400; login senha errada e email inexistente → 401 com **mesma** mensagem; `GET /me` sem token → 401; com token → user; token assinado com outro segredo → 401; `PATCH /me {selectedTrackId:"tech"}` → ok, `"xyz"` → 400 `UNKNOWN_TRACK`; 11º login em 1 min → 429.
- [ ] **Step 2:** FAIL. **Step 3:** Implementar. **Step 4:** `npm test && npm run typecheck` PASS.
- [ ] **Step 5:** Commit `feat(backend): sqlite schema and jwt auth`.

### Task 4: Rotas de trilhas e lições

**Files:** Create `backend/src/lessons/routes.ts`, `backend/src/lessons/unlock.ts`, `backend/test/lessons.test.ts`

**Interfaces — Produces:** `isUnlocked(lesson: Lesson, progress: Map<string, number /*bestStars*/>, content: Content): boolean`.

- [ ] **Step 1:** Testes: `/tracks` → 5 trilhas, `lessonCount` 2; `/tracks/tech` → `tech-01` `locked:false`, `tech-02` `locked:true`, `bestStars:0`; `/lessons/tech-02` → 403 `LESSON_LOCKED`; `/lessons/nada` → 404; `/lessons/basics-01` → lição completa (a API **entrega** `answer` e `correct`: o app precisa para feedback imediato; a nota oficial é recalculada no servidor).
- [ ] **Step 2–4:** FAIL → implementar → PASS.
- [ ] **Step 5:** Commit `feat(backend): tracks and lessons routes with unlock`.

### Task 5: Conclusão de aula, XP, estrelas, sequência, progresso

**Files:** Create `backend/src/progress/scoring.ts`, `backend/src/progress/streak.ts`, `backend/src/progress/routes.ts`, `backend/test/scoring.test.ts`, `backend/test/progress.test.ts`

**Interfaces — Produces:**
- `starsFor(correct:number, total:number): 0|1|2|3`
- `xpFor(correct:number, stars:number, firstCompletion:boolean): number`
- `localDate(nowUtc: Date, tzOffsetMinutes:number): string` (`YYYY-MM-DD`)
- `nextStreak(lastActive: string|null, today: string, current: number): number`
- Conclusão roda numa transação; `best_stars`/`best_correct` = máximo histórico; `attempts++`. Respostas a questões inexistentes são ignoradas; questão sem resposta conta errada; `answers` com mais de 50 chaves → 400.

- [ ] **Step 1:** `scoring.test.ts`: `starsFor(5,5)=3`, `(4,5)=2`, `(3,5)=1`, `(2,5)=0`, `(0,0)=0`; `xpFor(5,3,true)=65`, `xpFor(5,3,false)=13`, `xpFor(2,0,true)=0`; `localDate(2026-12-23T02:30Z, -180) = "2026-12-22"`, `localDate(2026-12-23T02:30Z, 0) = "2026-12-23"`; `nextStreak(null,"2026-12-23",0)=1`, `("2026-12-23","2026-12-23",4)=4`, `("2026-12-22","2026-12-23",4)=5`, `("2026-12-20","2026-12-23",4)=1`, virada de mês/ano `("2026-12-31","2027-01-01",2)=3`.
- [ ] **Step 2:** `progress.test.ts`: tudo certo em `basics-01` → `stars 3, xpEarned 65, streak 1, unlockedLessonId "basics-02"`; repetir → `xpEarned 13`, `unlockedLessonId null`; tentativa pior não reduz `bestStars`; 0 estrelas → xp 0, streak inalterado, `basics-02` continua bloqueada; completar lição bloqueada → 403; `tzOffsetMinutes: 9999` → 400; `/me/progress` reflete `xp`, `lessonsCompleted` (bestStars≥1) e `{trackId:"basics", completed:1, total:2}`.
- [ ] **Step 3–4:** FAIL → implementar → PASS.
- [ ] **Step 5:** Commit `feat(backend): lesson completion, xp, stars and streak`.

### Task 6: Proxy de imagens (Wikimedia Commons)

**Files:** Create `backend/src/images/wikimedia.ts`, `backend/src/images/cache.ts`, `backend/src/images/routes.ts`, `backend/test/images.test.ts`, `backend/README.md`

**Interfaces — Produces:**
- `class TtlCache<V> {constructor(ttlMs:number, maxEntries:number, now?: () => number); get(k): V|undefined; set(k, v): void}` (remove o mais antigo ao estourar).
- `searchWikimedia(q: string, fetchImpl: typeof fetch): Promise<WebImage[]>` — `GET https://commons.wikimedia.org/w/api.php` com `action=query&format=json&generator=search&gsrnamespace=6&gsrsearch=filetype:bitmap <q>&gsrlimit=6&prop=imageinfo&iiprop=url|extmetadata&iiurlwidth=640`; header `User-Agent` do Global Constraints; timeout 5s (`AbortSignal.timeout`); mapeia `thumburl`→`thumbUrl`, `url`, `extmetadata.Artist` (HTML removido), `LicenseShortName`; descarta não-imagens (svg/tif/pdf); máximo 5.
- Rota: chave de cache = `q.trim().toLowerCase()`; TTL 24h, 500 entradas; falha/timeout upstream → 200 `{images:[]}` + log warn, e **não** cacheia o vazio de erro. `Cache-Control: public, max-age=86400` no sucesso.

- [ ] **Step 1:** Testes com `fetchImpl` falso: resposta exemplo → 2 imagens mapeadas e `.svg` descartado; segunda chamada mesma query (caixa diferente) não chama fetch de novo; fetch lança → 200 `{images:[]}` e próxima chamada tenta de novo; `q` vazio ou 81 chars → 400; `TtlCache` expira após ttl e respeita `maxEntries`; sem token → 401.
- [ ] **Step 2–4:** FAIL → implementar → PASS.
- [ ] **Step 5:** README com como rodar (`npm i`, `npm run dev`, variáveis). Smoke real: `npm run dev` em background, `curl` register → `/tracks` → `/images?q=coffee` (confirma resposta real do Wikimedia); encerrar o processo. Commit `feat(backend): wikimedia image proxy with cache`.

---

## Parte B — App (`app/`)

Rodar `flutter create --org com.ohmyenglish --project-name ohmyenglish --platforms android,ios app` no Task 7. Dependências via `flutter pub add`. Lints: `flutter_lints` + `prefer_const_constructors`, `always_declare_return_types`, `avoid_print`.

### Task 7: Fundação do app

**Files:** Create `app/lib/main.dart`, `app/lib/app.dart`, `app/lib/core/config/env.dart`, `app/lib/core/theme/app_theme.dart`, `app/lib/core/network/api_client.dart`, `app/lib/core/network/api_exception.dart`, `app/lib/core/storage/token_storage.dart`, `app/lib/core/router/app_router.dart`, `app/lib/core/widgets/async_view.dart`, `app/test/core/api_client_test.dart`; Modify Android/iOS manifests.

**Interfaces — Produces:**
- `Env.apiBaseUrl` = `String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:3000')`.
- `AppTheme.light()` / `AppTheme.dark()` — Material 3, `ColorScheme.fromSeed(seedColor: Color(0xFF5B4BDB))`, secundária coral `0xFFFF7A59`, sucesso `0xFF2BB673`, erro `0xFFE5484D`; cantos 16; botões com altura mínima 52.
- `sealed class ApiException` com `NetworkException`, `UnauthorizedException`, `ServerException(code, message, status)`; mensagem pt-BR pronta para UI em `userMessage`.
- `abstract interface class TokenStorage {Future<String?> read(); Future<void> write(String); Future<void> clear();}` + `SecureTokenStorage`; provider `tokenStorageProvider`.
- `ApiClient(Dio dio, TokenStorage storage, {void Function()? onUnauthorized})` com `Future<Map<String,dynamic>> get(path, {query})`, `post(path, body)`, `patch(path, body)`; interceptor injeta Bearer; 401 → `storage.clear()` + `onUnauthorized()` + lança `UnauthorizedException`; timeouts 10s; mapeia corpo `{error:{code,message}}` para `ServerException`. Provider `apiClientProvider`.
- `AsyncView<T>({required AsyncValue<T> value, required Widget Function(T) data, VoidCallback? onRetry, bool Function(T)? isEmpty, String emptyText})` — loading (shimmer/indicator), erro com `userMessage` + "Tentar de novo", vazio.
- Rotas (go_router, `routerProvider`): `/login`, `/register`, `/onboarding`, `/home`, `/tracks/:trackId`, `/lessons/:lessonId`, `/profile`. Redirect: sem token → `/login`; com token e `selectedTrackId == null` → `/onboarding`.
- Android: `INTERNET`, `RECORD_AUDIO`; `<queries>` para `android.intent.action.TTS_SERVICE` e `android.speech.RecognitionService`; `usesCleartextTraffic="true"` **só** em `src/debug/AndroidManifest.xml`. iOS: `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription` em pt-BR. `minSdk` ≥ 23 se algum plugin exigir.

- [ ] **Step 1:** `api_client_test.dart` com `Dio` + adapter falso (implementar `HttpClientAdapter` no teste): adiciona header Bearer quando há token; 401 limpa storage e chama `onUnauthorized`; `{error:{code:"EMAIL_TAKEN",message:"x"}}` 409 → `ServerException(code:"EMAIL_TAKEN")`; erro de conexão → `NetworkException` com `userMessage` pt-BR.
- [ ] **Step 2–4:** FAIL → implementar → `flutter analyze && flutter test` PASS.
- [ ] **Step 5:** Commit `feat(app): core foundation (theme, api client, router)`.

### Task 8: Autenticação e onboarding

**Files:** Create `app/lib/features/auth/data/auth_repository.dart`, `app/lib/features/auth/domain/user.dart`, `app/lib/features/auth/presentation/auth_controller.dart`, `login_screen.dart`, `register_screen.dart`, `app/lib/features/onboarding/presentation/onboarding_screen.dart`, `app/test/features/auth/*_test.dart`

**Interfaces — Produces:**
- `User.fromJson` (contrato). `AuthRepository(ApiClient, TokenStorage)`: `login(email,password) → User`, `register(name,email,password) → User`, `me() → User`, `selectTrack(id) → User`, `logout()`.
- `authControllerProvider = AsyncNotifierProvider<AuthController, User?>` — `build()` lê token e chama `me()` (null se sem token ou 401); métodos `login`, `register`, `selectTrack`, `logout`. O router escuta este provider.
- Validação de formulário (funções puras em `auth/domain/validators.dart`): `validateEmail`, `validatePassword` (≥8), `validateName` (1..60) → `String?` pt-BR.
- Telas: logo "OhMyEnglish" + slogan "Inglês de verdade, do jeito que se fala."; botão com loading e desabilitado durante envio; erro do servidor em `SnackBar`; mostrar/ocultar senha; `autofillHints`. Onboarding: 5 cartões das trilhas (de `/tracks`), seleção única, "Começar".

- [ ] **Step 1:** Testes: validadores (`"a@b"` inválido, `"a@b.co"` ok, senha 7 chars → mensagem); widget test login com repo fake: campos vazios mostram erros e não chamam repo; login ok navega para `/home`; `ServerException INVALID_CREDENTIALS` mostra SnackBar "E-mail ou senha incorretos."; duplo toque no botão faz **uma** chamada.
- [ ] **Step 2–4:** FAIL → implementar → PASS.
- [ ] **Step 5:** Commit `feat(app): auth and onboarding`.

### Task 9: Home, trilhas e imagens da web

**Files:** Create `app/lib/features/tracks/domain/track.dart`, `data/tracks_repository.dart`, `presentation/home_screen.dart`, `presentation/track_screen.dart`, `app/lib/features/images/data/image_repository.dart`, `app/lib/features/images/presentation/web_image.dart`, tests.

**Interfaces — Produces:**
- `TrackSummary`, `LessonCard` (`fromJson`). `TracksRepository`: `tracks()`, `track(id) → ({TrackSummary track, List<LessonCard> lessons})`, `progress() → Progress{xp, streak, lessonsCompleted, tracks}`.
- Providers: `tracksProvider`, `trackDetailProvider` (family por id), `progressProvider`.
- `ImageRepository.search(String q) → Future<List<WebImage>>` (nunca lança: erro → `[]`); `imageSearchProvider` = `FutureProvider.family<List<WebImage>, String>` mantido vivo (cache da sessão).
- `WebImage({required String query, required String emoji, required String label, double size})`: mostra `CachedNetworkImage(thumbUrl)` do primeiro resultado; durante busca → placeholder suave; sem resultado **ou** erro de carregamento da URL → emoji grande sobre fundo tonal; `Semantics(label: label, image: true)`; crédito de autor/licença em texto pequeno quando há imagem.
- Home: saudação com nome, chip de 🔥 sequência e ⭐ XP, trilha selecionada em destaque com "Continuar" (próxima lição desbloqueada não concluída), grid das demais trilhas, pull-to-refresh, ícone perfil. Track: lista de lições com estrelas, cadeado nas bloqueadas (toque mostra "Conclua a lição anterior com pelo menos 1 estrela").

- [ ] **Step 1:** Testes: `WebImage` com provider sobrescrito retornando `[]` mostra o emoji e o label semântico; retornando erro idem; Home com repos fakes mostra 5 trilhas, sequência e XP; `AsyncView` erro mostra "Tentar de novo" e reexecuta; lição bloqueada não navega.
- [ ] **Step 2–4:** FAIL → implementar → PASS.
- [ ] **Step 5:** Commit `feat(app): home, tracks and web images`.

### Task 10: Domínio da aula (puro, testado)

**Files:** Create `app/lib/features/lesson/domain/lesson.dart`, `answer_matcher.dart`, `lesson_session.dart`, `app/test/features/lesson/answer_matcher_test.dart`, `lesson_session_test.dart`, `app/test/fixtures/lesson_basics_01.json` (cópia de `backend/content/lessons/basics-01.json`).

**Interfaces — Produces:**
- Modelos do contrato (`Lesson`, `Vocab`, `Dialogue`, `DialogueNode`, `Choice`, `QuizQuestion`, `QuizType`) com `fromJson`; `fromJson` lança `FormatException` com o campo faltante.
- `AnswerMatcher.normalize(String) → String`: minúsculas, apóstrofos tipográficos → `'`, expande contrações (`i'm→i am, you're, it's, what's, don't, can't→can not, won't→will not, i'll, that's, let's→let us, im→i am`), remove pontuação, colapsa espaços. `AnswerMatcher.matches(String heard, String expected, {double threshold = 0.8}) → bool` via similaridade de Levenshtein normalizada sobre as strings normalizadas.
- `LessonSession` imutável com `copyWith`; `phase: LessonPhase {learn, dialogue, quiz, finished}`; `learnIndex`, `currentNodeId`, `lastFeedback: ChoiceFeedback?{correct, feedbackPt}`, `dialogueMistakes`, `quizIndex`, `answers: Map<String,String>`. Métodos puros que devolvem nova sessão: `nextCard()`, `chooseOption(choiceId)`, `answerQuiz(String value)`, getters `correctCount`, `progress` (0..1 ao longo das 3 fases), `currentQuestion`, `currentNode`. Escolha errada → fica no nó com feedback; correta com `next=="END"` → fase `quiz`; última questão respondida → `finished`. Chamadas em fase errada lançam `StateError`.

- [ ] **Step 1:** `answer_matcher_test`: `matches("I'm good","im good.")`, `matches("I am good","I’m good")`, `matches("what's up","whats up")`, `matches("see ya","see you") == false` (similaridade 0.71 < 0.8); `matches("ship it","shipit")` true; `matches("","hey")` false; `normalize("  Hey,   WHAT'S up?! ") == "hey what is up"`.
- [ ] **Step 2:** `lesson_session_test` com a fixture: percorrer 6 cards → `dialogue`; escolha errada mantém nó e `dialogueMistakes == 1`; caminho correto até `END` → `quiz`; responder tudo certo → `finished`, `correctCount == 5`; `progress` cresce monotonicamente de 0 a 1; `answerQuiz` na fase `learn` lança `StateError`.
- [ ] **Step 3–4:** FAIL → implementar → PASS.
- [ ] **Step 5:** Commit `feat(app): lesson domain (session state machine, answer matcher)`.

### Task 11: Tela da aula (Ver & Ouvir → Conversa → Quiz → Resultado)

**Files:** Create `app/lib/core/speech/tts_service.dart`, `stt_service.dart`, `app/lib/features/lesson/data/lesson_repository.dart`, `presentation/lesson_controller.dart`, `presentation/lesson_screen.dart`, `presentation/steps/learn_step.dart`, `dialogue_step.dart`, `quiz_step.dart`, `result_view.dart`, tests.

**Interfaces — Consumes:** Task 10 (`LessonSession`, `AnswerMatcher`), Task 9 (`WebImage`, `progressProvider`, `trackDetailProvider`).
**Produces:**
- `abstract interface class TtsService {Future<void> speak(String text); Future<void> stop();}` (`FlutterTtsService`: `en-US`, rate 0.45, aguarda fim da fala) e `abstract interface class SttService {Future<bool> available(); Future<String?> listenOnce({Duration timeout});}` (`SpeechToTextService`, `localeId: 'en_US'`); providers `ttsProvider`, `sttProvider` (substituídos por fakes nos testes).
- `LessonRepository`: `lesson(id)`, `complete(id, answers, tzOffsetMinutes) → LessonResult`.
- `lessonControllerProvider` (family por lessonId) com estado `AsyncValue<LessonSession>` e `submitState: AsyncValue<LessonResult?>`; envia `DateTime.now().timeZoneOffset.inMinutes`; após sucesso invalida `progressProvider` e `trackDetailProvider(trackId)`.
- UI: barra de progresso no topo + botão fechar (confirma "Sair da aula? Seu progresso nesta aula será perdido."). **Learn:** `WebImage` grande, termo, botão 🔊 (fala automaticamente ao entrar no card), significado aparece só após tocar "Mostrar significado" (reconhecer antes de traduzir), exemplo. **Dialogue:** balões de chat (personagem com emoji), fala via TTS, botão 🔊 repetir, tradução sob demanda; escolhas como botões; se `speakingEnabled` e `stt.available()`, botão 🎤 "Falar" que usa `AnswerMatcher` contra as escolhas e seleciona a melhor correspondência, ou mostra "Não entendi, tente de novo ou toque numa opção."; feedback colorido + haptic (`HapticFeedback.lightImpact` acerto / `mediumImpact` erro). **Quiz:** `image_to_word` mostra `WebImage` + opções de texto; `audio_to_image` toca o termo e mostra grade 2x2 de `WebImage`s; `fill_blank` frase com lacuna + opções; após responder mostra certo/errado e "Continuar". **Result:** estrelas animadas, acertos, XP ganho, sequência, botões "Próxima lição" (se `unlockedLessonId`) / "Voltar à trilha" / "Refazer". Falha no envio → mensagem + "Tentar de novo" sem perder respostas.

- [ ] **Step 1:** Widget tests com fakes (repo, TTS registra textos falados, STT retorna string fixa): fluxo completo de `basics-01` chega ao resultado e chama `complete` uma vez com 5 respostas; TTS chamado com o termo do 1º card; significado oculto até tocar; com STT retornando "im good" a escolha correspondente é marcada; com `complete` falhando a tela mostra "Tentar de novo" e um segundo toque reenvia as mesmas respostas; botão 🎤 ausente quando `speakingEnabled == false`.
- [ ] **Step 2–4:** FAIL → implementar → PASS.
- [ ] **Step 5:** Commit `feat(app): lesson player with tts, speech and quiz`.

### Task 12: Perfil e verificação final

**Files:** Create `app/lib/features/profile/presentation/profile_screen.dart`, `app/README.md`, `README.md` (raiz), test.

- [ ] **Step 1:** Perfil: nome, e-mail, XP, sequência, lições concluídas, progresso por trilha (barras), trocar trilha principal, "Sair". Widget test: mostra `xp` e barras de 5 trilhas; "Sair" chama `logout` e vai para `/login`.
- [ ] **Step 2:** Verificação completa — todos devem passar e a saída vai no relatório:
  - `cd backend && npm test && npm run typecheck`
  - `cd app && flutter analyze` (0 issues) `&& flutter test`
  - `cd app && flutter build apk --debug`
  - Smoke ponta a ponta com o back end rodando: register → PATCH /me → GET /lessons/basics-01 → POST complete com as respostas certas tiradas do JSON → `/me/progress` mostra xp 65.
- [ ] **Step 3:** READMEs: como rodar backend, como rodar o app (`flutter run --dart-define=API_BASE_URL=http://<ip-da-máquina>:3000` em aparelho físico), como adicionar uma aula nova (JSON + `npm test` valida).
- [ ] **Step 4:** Commit `feat(app): profile; docs`.
