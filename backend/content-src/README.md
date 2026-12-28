# Fonte das aulas

Um arquivo por unidade: `<trilha>/unit-<1..5>.json`, uma lista de aulas. Unidade 1 = ordens 3–10 (1 e 2 são as aulas da v1,
em `content/lessons`), unidade 2 = 11–20, ... unidade 5 = 41–50. Ordens terminadas em 9 e 0 são `conversation`.
Depois de editar: `npm run content:build` (valida e grava `content/lessons/*.json`) e `npm test`.

## Aula comum
```json
{ "order": 3, "title": "Grabbing coffee", "level": 1,
  "vocab": [["iced coffee", "café gelado", "🧋", "glass of iced coffee on a table", "Can I get an iced coffee?"]],
  "scene": ["Mia", "👩", "Você encontra a Mia na cafeteria."],
  "turns": [{ "text": "Hey! What are you getting?", "pt": "Oi! O que você vai pedir?",
    "ok": ["Probably an iced coffee. You?", "Natural! Devolver com \"You?\" mantém a conversa."],
    "bad": [["I am a coffee.", "Isso diz que você é um café. Use \"I'll have...\"."],
            ["Yes, I do.", "Não responde \"what\": ela quer saber o quê."]] }] }
```
- `vocab`: 6 itens `[termo, significado em pt, emoji, busca de imagem em inglês, exemplo]`. O exemplo contém o termo,
  idêntico, exatamente 1 vez. Emojis diferentes dentro da aula. Termos e títulos não se repetem na trilha.
- `turns`: 4 falas do personagem, cada uma com 1 resposta certa e 2 erradas.

## Aula de conversação
```json
{ "order": 9, "title": "Talk: ...", "level": 1, "kind": "conversation", "vocab": ["...6 itens"], "scene": ["...", "...", "..."],
  "turns": [{ "text": "Hi! Do you have a reservation?", "pt": "Oi! Você tem reserva?",
    "goalPt": "Diga que sim, que você tem uma reserva.", "hint": "Yes, I have...",
    "answers": ["(Yes,) I have a reservation", "(Yes,) I do", "(Yes,) I [booked|reserved] a room"],
    "feedbackPt": "\"I do\" sozinho já responde." }] }
```
- 5 `turns`. O aluno não vê opções, só `goalPt` (o que dizer, em português) e, se pedir, `hint` (começo da frase).
- `answers`: 3 a 8 padrões. `(x)` é opcional, `[a|b]` são alternativas, `{*}` aceita de 1 a 3 palavras quaisquer
  (nome, cidade). Não aninhe. Máximo de 60 variantes por fala. Sem algarismos, preços nem horas com números.
- Contrações e `gonna/wanna/yeah/please` já são equivalentes na correção: não precisa listar `I'm` e `I am`.
