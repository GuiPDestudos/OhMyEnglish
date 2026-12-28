# OhMyEnglish — Back end

API local (Node 22 + TypeScript + Fastify + SQLite) do app OhMyEnglish. Custo zero: sem chaves de API nem serviços pagos.

## Como rodar

```bash
cd backend
npm i
npm run dev        # http://localhost:3000 (recarrega ao salvar)
npm test           # testes (Vitest)
npm run typecheck  # tsc --noEmit
npm start          # sem watch
```

No emulador Android o app acessa a máquina em `http://10.0.2.2:3000`.

## Variáveis de ambiente

| Variável | Padrão | Observação |
|---|---|---|
| `PORT` | `3000` | |
| `HOST` | `127.0.0.1` | só a própria máquina enxerga o servidor (veja abaixo) |
| `DB_PATH` | `./data/ohmyenglish.db` | arquivo SQLite (a pasta é criada); `:memory:` para efêmero |
| `JWT_SECRET` | gerado | mínimo de 32 caracteres; **obrigatório** se `NODE_ENV=production` |
| `CORS_ORIGINS` | vazio | lista separada por vírgula; sem ela o CORS fica desligado (o app é só mobile) |

**Segredo JWT em desenvolvimento:** sem `JWT_SECRET`, o servidor gera 48 bytes aleatórios (base64url) e grava em
`<pasta do DB_PATH>/.jwt-secret` (permissão 0600), reutilizando-o nas próximas subidas. Com `DB_PATH=:memory:` o
segredo é efêmero. O arquivo está no `.gitignore`.

### Testando em aparelho físico

Por padrão o servidor só escuta em `127.0.0.1`. Para o celular alcançá-lo pela rede:

```bash
HOST=0.0.0.0 npm run dev
# no app: flutter run --dart-define=API_BASE_URL=http://<ip-da-máquina>:3000
```

> Use `HOST=0.0.0.0` **somente em rede confiável** (sua casa, não Wi-Fi público): a API fica acessível a qualquer
> dispositivo da rede e não usa HTTPS.

## Deploy no Render (teste)

O `render.yaml` da raiz descreve o serviço. No painel do Render: **New > Blueprint**, conecte o repositório e confirme.

Depois gere o app apontando para a URL do serviço (em `app/`):

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://<serviço>.onrender.com
```

Limites do plano grátis:

- **Contas e progresso são apagados** a cada deploy, reinício ou 15 min sem uso, e todos precisam se cadastrar de novo.
  O `JWT_SECRET` muda a cada início para que um login antigo não valha no banco novo.
- A primeira requisição depois de dormir leva cerca de 1 minuto.
- O limite de tentativas de login usa o IP visto pelo servidor. Atrás do proxy do Render, vários usuários podem dividir
  o mesmo limite de 10 por minuto.

Para usuários reais, use um serviço pago com disco, `DB_PATH` apontando para o disco e `JWT_SECRET` fixo.

## Decisões de segurança aceitas

- **Enumeração de e-mail no cadastro:** `POST /auth/register` responde 409 `EMAIL_TAKEN`, revelando que o e-mail existe.
  Aceito na v1 pela clareza para o usuário.
- **`tzOffsetMinutes` vem do cliente:** o fuso usado na sequência de dias é informado pelo app (validado entre -720 e 840).
  Um cliente adulterado pode manipular a própria sequência; não há ganho além disso.
- **Sem bloqueio por conta:** há limite de taxa por IP em `/auth/*` e por usuário em `/images`, `/lessons/:id/complete` e `POST /me/review`,
  mas nenhuma trava de conta após tentativas de senha erradas.
- **XP de repetição:** uma lição repetida só rende XP (um quinto) se a última concessão nela foi há mais de 20 horas.

## Rotas

Todas exigem `Authorization: Bearer <jwt>`, exceto `/health` e `/auth/*`.
Erros sempre no formato `{"error":{"code":"UPPER_SNAKE","message":"texto pt-BR"}}`.

`GET /health` · `POST /auth/register` · `POST /auth/login` · `GET|PATCH /me` · `GET /tracks` · `GET /tracks/:id` ·
`GET /lessons/:id` · `POST /lessons/:id/complete` · `GET /me/progress` · `GET|POST /me/review` · `GET /images?q=`

Contrato base: `docs/superpowers/plans/2026-12-23-ohmyenglish.md`; adições:
`docs/superpowers/plans/2026-12-28-aulas-conversacao-logo.md`.

### Trilhas, unidades e conversação

- `GET /tracks/:id` → `{track, units:[{number,title}], lessons:[{id,title,order,level,locked,bestStars,unit,kind}]}`.
  Unidades de 10 aulas; a primeira de cada uma (1, 11, 21...) está sempre aberta, as demais pedem 1 estrela na anterior.
- `GET /lessons/:id` → `{lesson}` com `kind`: `standard` (`dialogue` + `quiz`) ou `conversation`
  (`conversation.turns[]` com `id, text, translationPt, goalPt, hint, answers[], feedbackPt`; 5 falas).
- `POST /lessons/:id/complete` `{answers, tzOffsetMinutes}`: em conversação, `answers` é `{turnId: texto falado}` e
  conta ponto só o que `gradeSpeech` (`src/lessons/speech.ts`) considera exato. O resultado traz `dailyXp` e `dailyGoal`.
  A regra de correção é repetida no app; `test/fixtures/speech-vectors.json` é o contrato entre os dois.

### Meta diária e revisão

- `PATCH /me` `{selectedTrackId?, dailyGoal?}` (ao menos um); `dailyGoal` é 50, 100 (padrão) ou 200.
- `GET /me/progress` também traz `dailyXp` (zera quando o dia do aluno vira), `dailyGoal` e `reviewCount`.
- Palavra errada (ou sem resposta) num quiz entra na revisão. `GET /me/review` → até 10 itens vencidos
  `{lessonId,vocabId,term,meaningPt,emoji,imageQuery,example,options[4]}`.
- `POST /me/review` `{answers:[{lessonId,vocabId,answer}], tzOffsetMinutes}` (máx. 10) →
  `{result:{correct,total,xpEarned,totalXp,streak,dailyXp,dailyGoal,remaining}}`. 1º acerto: volta em 24h; 2º: sai da
  revisão; erro: volta já. 3 XP por acerto. Itens não vencidos, repetidos ou fora do conteúdo são ignorados.

## Conteúdo

Cada trilha tem 50 aulas (5 unidades de 10; ordens terminadas em 9 e 0 são conversação).

- `content/lessons/*-01.json` e `*-02.json` são escritas à mão.
- Da 3 à 50 a fonte é `content-src/<trilha>/unit-<n>.json` (formato em `content-src/README.md`). Não edite os JSON
  gerados: edite a fonte e rode os comandos abaixo.

```bash
npm run content:check   # valida só a fonte (aceita uma trilha: npm run content:check -- travel)
npm run content:build   # valida e grava content/lessons/*.json
npm test                # valida o conteúdo gerado e confere que está em dia com a fonte
```

Se for uma trilha nova, inclua-a em `content/tracks.json` (cor `#RRGGBB` em maiúsculas e `units` com um título por
10 aulas) e em `TRACKS` de `scripts/build-content.mjs`. Na carga o servidor recusa conteúdo inconsistente
(`src/content/validate.ts`) e lista todas as violações.

## Imagens

`GET /images?q=coffee` consulta o Wikimedia Commons (sem chave) e devolve só URLs.
Aceita só URLs `https` de `upload.wikimedia.org` / `thumb.wikimedia.org`. Se o Wikimedia falhar ou demorar mais de 5s,
responde `{"images":[]}` (`no-store`) e o app usa emoji + texto.

Para não sobrecarregar o Wikimedia:

- **Cache:** em memória (24h) e na tabela `image_cache`, que sobrevive a reinícios. Achados valem 30 dias, buscas
  vazias 1 dia; no máximo 5000 linhas. Erros não são cacheados.
- **Fila:** uma chamada por vez, com 250 ms entre inícios. Buscas iguais simultâneas dividem a mesma chamada. Quem
  esperar mais de 8 s recebe vazio.
- **429/503:** as chamadas param pelo `Retry-After` (padrão 60 s, teto 10 min); o cache continua respondendo.
- **Busca de reserva:** se a frase completa não achar nada, tenta uma vez com as 2 primeiras palavras de conteúdo.
