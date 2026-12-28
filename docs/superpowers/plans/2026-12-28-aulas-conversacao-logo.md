# 50 aulas, conversação, logo e melhorias — Plano

**Spec:** ../specs/2026-12-28-aulas-conversacao-logo-design.md
**Execução:** equipe (engenheiro = sessão principal; mestre-de-obras executa). Sem commits até o usuário pedir.

## Restrições globais
- Custo zero. Textos de UI em pt-BR; conteúdo em inglês americano informal.
- Alvos de toque >= 48dp, textos com contraste AA, claro e escuro, sem overflow com fonte 2x.
- Erros de API no formato já existente (`ApiError`). Migração nova, nunca editar as publicadas.
- Não quebrar ids `*-01` e `*-02`. Não editar arquivos de outra tarefa.

## Contratos

### Fonte (`backend/content-src/<track>/unit-<n>.json`) → `backend/scripts/build-content.mjs` → `backend/content/lessons/*.json`
Aula gerada = formato atual + `kind: "standard"`. Aula de conversação:
```json
{ "id":"travel-09","trackId":"travel","order":9,"title":"...","level":1,"kind":"conversation","speakingEnabled":true,
  "vocab":[...6],
  "conversation":{"characterName":"","characterEmoji":"","settingPt":"",
    "turns":[{"id":"t1","text":"","translationPt":"","goalPt":"","hint":"","answers":["..."],"feedbackPt":""}]}}
```
Sem `dialogue` nem `quiz`. `kind` ausente (aulas da v1) = `standard`.
`tracks.json`: cada trilha ganha `units: [{ "title": "..." }]` (5).

### API
- `GET /tracks/:id` → `{track, units:[{number,title}], lessons:[{...atual, unit, kind}]}`
- `GET /lessons/:id` → `{lesson}` (com `kind`)
- `POST /lessons/:id/complete` `{answers, tzOffsetMinutes}`: em conversação `answers` = `{turnId: texto falado}`;
  acerto = `gradeSpeech(...).exact`; total = nº de turnos. Mesma resposta de hoje + `dailyXp`, `dailyGoal`.
- `GET /me/progress` → atual + `dailyXp`, `dailyGoal`, `reviewCount` (itens vencidos)
- `PATCH /me` `{selectedTrackId?, dailyGoal?}` (ao menos um); `dailyGoal` ∈ {50,100,200}; padrão 100. `user` ganha `dailyGoal`.
- `GET /me/review` → `{items:[{lessonId,vocabId,term,meaningPt,emoji,imageQuery,example,options:[4 termos]}]}` (máx. 10, vencidos)
- `POST /me/review` `{answers:[{lessonId,vocabId,answer}], tzOffsetMinutes}` → `{result:{correct,total,xpEarned,totalXp,streak,dailyXp,dailyGoal,remaining}}`

### gradeSpeech(heard, answers) → {exact, close, score, bestAnswer, words:[{text, ok}], extras:[string]}
Igual em TS (`backend/src/lessons/speech.ts`) e Dart (`app/lib/features/lesson/domain/speech_grader.dart`); vetores
compartilhados em `backend/test/fixtures/speech-vectors.json`, copiados para `app/test/fixtures/`.
1. **Tokens**: minúsculas; aspas curvas → `'`; `can't|cannot|cant`→`can not`; `won't|wont`→`will not`; `let's|lets`→`let us`;
   `n't`→` not`; `'m`→` am`; `'re`→` are`; `'ll`→` will`; `'ve`→` have`; `'d`→` would`;
   `(it|he|she|that|what|where|who|how|there|here|when)'s`→` is`; sem apóstrofo: `im, dont, doesnt, didnt, isnt, arent,
   wasnt, havent, hasnt, couldnt, wouldnt, shouldnt, ive, youre, theyre, thats, whats` idem. Outros `'` são removidos.
   Demais não `[a-z0-9]` viram espaço. `gonna→going to, wanna→want to, gotta→got to, kinda→kind of, lemme→let me,
   gimme→give me, yeah|yep|yup→yes, nope|nah→no, ok→okay, cause|cuz→because`. Números 0–20 e dezenas até 90 → palavra.
   Descarta `um uh uhm er hmm ah oh`.
2. **Alinhamento** por distância de edição de tokens (custo 1). `{*}` na resposta aceita consome 1 a 3 tokens sem custo.
   Token a mais em `please well so okay yes sure just actually` custa 0. Iguais ao juntar tudo sem espaços = distância 0.
   Duas palavras seguidas de um lado iguais a uma do outro ("back end"/"backend") casam com custo 0.
3. Melhor resposta = menor distância / nº de tokens; empate = a primeira. `exact` = distância 0; `score` = max(0, 1 - distância/nº tokens);
   `close` = !exact && score >= 0.6. `words` = palavras exibíveis da melhor resposta, `ok` se todos os tokens dela casaram
   (`{*}` é exibido como `…`). `extras` = tokens a mais que custaram. `heard` vazio → exact/close false, score 0, melhor = primeira.

## Tarefas
- **T1 Backend**: schema (união por `kind`), validação, unidades/desbloqueio (`order % 10 === 1` sempre livre), `speech.ts`,
  progresso, revisão, meta diária, testes do script, README.
- **T2 App – marca**: fonte, `BrandMark`/`BrandHeader`, tema, ícones Android (adaptativo) e iOS, splash nativo.
- **T3 App – funções**: modelos, `ConversationStep`, `speech_grader.dart`, trilha por unidades, revisão, meta diária, README.
- **T4–T8 Conteúdo**: 48 aulas por grupo.
- **T9 Integração** (engenheiro): gerar conteúdo, suítes completas, app contra a API real, vistoria de amostra das aulas.

## Foco da revisão (cada item tem teste na tarefa dona)
1. "I has a reservation" não passa (T1/T3). 2. Sem microfone/permissão a aula de conversa é concluída digitando (T3).
3. Banco da v1 com progresso migra e mantém estrelas (T1). 4. Meta diária vira o dia pelo fuso do aluno (T1).
5. Item de revisão cuja aula/palavra sumiu do conteúdo é ignorado sem 500 (T1).
