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
| `DB_PATH` | `./data/ohmyenglish.db` | arquivo SQLite (a pasta é criada) |
| `JWT_SECRET` | `dev-secret-change-me` | **obrigatório** se `NODE_ENV=production` |

## Rotas

Todas exigem `Authorization: Bearer <jwt>`, exceto `/health` e `/auth/*`.
Erros sempre no formato `{"error":{"code":"UPPER_SNAKE","message":"texto pt-BR"}}`.

`GET /health` · `POST /auth/register` · `POST /auth/login` · `GET|PATCH /me` · `GET /tracks` · `GET /tracks/:id` ·
`GET /lessons/:id` · `POST /lessons/:id/complete` · `GET /me/progress` · `GET /images?q=`

Contrato completo: `docs/superpowers/plans/2026-12-23-ohmyenglish.md`.

## Adicionando uma aula

1. Crie `content/lessons/<id>.json` (copie uma existente; o `id` deve ser igual ao nome do arquivo).
2. Se for uma trilha nova, inclua-a em `content/tracks.json` (cor `#RRGGBB` em maiúsculas).
3. Rode `npm test`: `test/content.test.ts` valida ids únicos, quiz x vocabulário, diálogo, informalidade etc.
   e lista todas as violações encontradas.

## Imagens

`GET /images?q=coffee` consulta o Wikimedia Commons (sem chave) e devolve só URLs, com cache em memória de 24h.
Se o Wikimedia falhar ou demorar mais de 5s, responde `{"images":[]}` e o app usa emoji + texto.
