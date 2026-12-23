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

## Decisões de segurança aceitas

- **Enumeração de e-mail no cadastro:** `POST /auth/register` responde 409 `EMAIL_TAKEN`, revelando que o e-mail existe.
  Aceito na v1 pela clareza para o usuário.
- **`tzOffsetMinutes` vem do cliente:** o fuso usado na sequência de dias é informado pelo app (validado entre -720 e 840).
  Um cliente adulterado pode manipular a própria sequência; não há ganho além disso.
- **Sem bloqueio por conta:** há limite de taxa por IP em `/auth/*` e por usuário em `/images` e `/lessons/:id/complete`,
  mas nenhuma trava de conta após tentativas de senha erradas.
- **XP de repetição:** uma lição repetida só rende XP (um quinto) se a última concessão nela foi há mais de 20 horas.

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
Aceita só URLs `https` de `upload.wikimedia.org` / `thumb.wikimedia.org`. Se o Wikimedia falhar ou demorar mais de 5s, responde `{"images":[]}` e o app usa emoji + texto. Buscas vazias ficam em cache por 5 minutos (`no-store`).
