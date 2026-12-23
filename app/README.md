# OhMyEnglish — App (Flutter)

App de inglês do dia a dia: **imagem → som → conversa → quiz**. Material 3, tema claro/escuro, textos em pt-BR.

## Requisitos
- Flutter 3.47 / Dart 3.12, Android SDK (para Android) ou Xcode (para iOS).
- Back end rodando (veja `../backend/README.md`).

## Como rodar
```bash
cd app
flutter pub get
flutter run                         # emulador Android: usa http://10.0.2.2:3000
# aparelho físico (o back end precisa escutar na rede: HOST=0.0.0.0 npm run dev)
flutter run --dart-define=API_BASE_URL=http://<ip-da-máquina>:3000
```

## Qualidade
```bash
flutter analyze        # deve dar 0 issues
flutter test           # unitários + widgets (todos com fakes, sem back end)
flutter build apk --debug
```
`usesCleartextTraffic` (HTTP simples) só existe em `android/app/src/debug`.

## Arquitetura
Por feature: `lib/features/<feature>/{data,domain,presentation}`.
- `core/`: tema, cliente HTTP (`ApiClient` com Dio), erros pt-BR, rotas (go_router), TTS/STT atrás de interfaces.
- Estado: Riverpod 3 sem codegen. Retry automático desligado (`noAutoRetry`): erros mostram "Tentar de novo".
- `lesson/domain`: `LessonSession` (máquina de estados pura) e `AnswerMatcher` (comparação tolerante da fala).
- Imagens: sempre da web via `GET /images` (nada empacotado); sem imagem, o app mostra emoji + texto.

## Como adicionar uma aula nova
O conteúdo vive no back end: crie `backend/content/lessons/<id>.json`, registre a trilha em `tracks.json`
e rode `cd backend && npm test` — os testes de conteúdo apontam inconsistências (quiz sobre palavra não
ensinada, resposta fora das opções, nó inalcançável, inglês formal). O app não precisa mudar.
