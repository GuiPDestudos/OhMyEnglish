# OhMyEnglish — App (Flutter)

App de inglês do dia a dia: **imagem → som → conversa → quiz**. Material 3, tema claro/escuro, textos em pt-BR.

## O que o app faz
- **Trilhas por unidades**: cada grupo é dividido em unidades de 10 aulas; a tela abre perto da próxima aula.
- **Aulas de conversação**: o personagem pergunta (com voz) e o aluno responde falando ou digitando, sem ver
  opções. Há dica e tradução sob demanda, até 3 tentativas por fala e, depois delas, uma resposta-modelo.
  Quando a resposta chega perto, as palavras que faltaram aparecem como `___`.
- **Revisão**: palavras erradas nos quizzes voltam em "Revisar palavras" (até 10 por vez).
- **Meta diária**: 50, 100 (padrão) ou 200 XP, escolhida no Perfil e acompanhada na tela inicial.

### Limites da conversação
- Não é conversa livre nem usa IA: a resposta é comparada com uma lista de respostas aceitas por fala, então
  uma frase correta fora da lista não é aceita.
- A correção é sobre o texto reconhecido, não sobre a pronúncia.
- Falar exige permissão de microfone e reconhecimento de voz em **inglês (en-US)** instalado no aparelho.
  Sem isso (ou pelo botão "Digitar resposta"), a aula é concluída digitando.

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
- `lesson/domain`: `LessonSession` (máquina de estados pura) e `gradeSpeech` (correção da fala, palavra por
  palavra). A mesma regra existe em `../backend/src/lessons/speech.ts`, que dá a nota oficial; os dois lados
  usam os mesmos vetores (`test/fixtures/speech-vectors.json` é cópia de `../backend/test/fixtures/`).
  Mudou a regra: mude os dois e copie o arquivo.
- Imagens: sempre da web via `GET /images` (nada empacotado); sem imagem, o app mostra emoji + texto.

## Como adicionar uma aula nova
O conteúdo vive no back end: a fonte fica em `backend/content-src` (veja o `README.md` de lá). Depois de editar,
rode `cd backend && npm run content:build && npm test`. O app não precisa mudar. `flutter test` também carrega
todas as aulas geradas e confere que cada resposta aceita nas conversas passa na correção do app.
