# OhMyEnglish

App mobile para aprender **inglês do dia a dia** (informal, falado), aprendendo como criança:
primeiro **reconhecer imagem e som**, depois conversar, e fechar cada aula com um **quiz**.
Trilhas: Básico, Engenharia da Computação, Trabalho, Estudos e Viagens. **Custo zero**: sem IA paga, sem
chaves de API, sem hospedagem.

| Pasta | O que é |
|---|---|
| `app/` | App Flutter (Riverpod, go_router, dio) — [README](app/README.md) |
| `backend/` | API Node/TypeScript (Fastify + SQLite), conteúdo das aulas em JSON, proxy de imagens do Wikimedia Commons — [README](backend/README.md) |
| `docs/` | Design e plano de implementação |

## Começando
```bash
# 1) back end
cd backend && npm i && npm run dev        # http://localhost:3000

# 2) app (outro terminal)
cd app && flutter pub get && flutter run  # emulador Android acessa o back end em 10.0.2.2:3000
```
Em aparelho físico: `HOST=0.0.0.0 npm run dev` no back end e
`flutter run --dart-define=API_BASE_URL=http://<ip-da-máquina>:3000` no app.

## Testes
```bash
cd backend && npm test && npm run typecheck
cd app && flutter analyze && flutter test
```

## Adicionar uma aula
Crie `backend/content/lessons/<id>.json` e registre em `tracks.json`; `npm test` valida o conteúdo.
