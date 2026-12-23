# OhMyEnglish — Design (v1, custo zero)

Data: 2026-12-23

## Intenção
App mobile para aprender **inglês do dia a dia** (informal, falado), não inglês de livro.
Método inspirado em como crianças aprendem: **reconhecer imagem + som antes de ler/escrever**.
Cada aula é uma **conversação roteirizada** e termina com **quiz**.

Trilhas iniciais: **Básico (dia a dia)**, **Engenharia da Computação**, **Trabalho**, **Estudos**, **Viagens**.

## Restrição dura
**Nada que gere custo.** Sem IA paga, sem serviços pagos de auth, sem hospedagem paga.

## Metas
- Fluxo completo: cadastro/login → onboarding (escolha de trilha) → home com trilhas → aula
  (etapas: Ver&Ouvir → Conversa → Quiz) → resultado (XP, estrelas) → progresso/perfil.
- Imagens buscadas da web na hora (Wikimedia Commons, sem chave). Nada de imagem empacotada no app.
- Áudio por TTS nativo do aparelho (`flutter_tts`); fala do aluno por reconhecimento nativo
  (`speech_to_text`) apenas nas aulas avançadas, sempre com alternativa de tocar.
- Back end local com contas, conteúdo, progresso, proxy/cache de imagens.
- Testes de inconsistência (conteúdo) e de bugs (unidade, API, widgets).

## Não-metas (v1)
IA generativa, pagamentos, push notifications, hospedagem, social/ranking online.

## Anti-metas
- Virar inglês formal/“de prova”.
- Aula que trava sem internet de imagem (sempre há fallback: emoji/ícone + texto).
- Conteúdo inconsistente (quiz perguntando palavra que a aula não ensinou, resposta correta ausente
  das opções, IDs duplicados) — bloqueado por teste automatizado.

## Abordagens consideradas
1. **Flutter + back end Node/TypeScript (Fastify + SQLite)** — escolhida. Flutter já instalado;
   Node já instalado; SQLite não precisa de servidor; Fastify é simples e testável.
2. Flutter + back end em Dart (shelf) — uma linguagem só, mas ecossistema de auth/validação mais fraco.
3. Flutter sem back end (tudo local) — mais simples, mas o usuário pediu back end, e a chave/cache de
   imagens e o progresso multi-dispositivo ficariam de fora.

## Decisões (minhas, corrigíveis)
- **App:** Flutter, Riverpod (estado), go_router (rotas), dio (HTTP), flutter_secure_storage (token),
  cached_network_image (cache temporário de imagens no aparelho), Material 3 com tema próprio.
  Arquitetura por feature: `data / domain / presentation`.
- **Back end:** Node 22 + TypeScript, Fastify, Zod (validação), better-sqlite3, JWT (@fastify/jwt),
  bcryptjs, Vitest. Conteúdo das aulas em JSON versionado no repo, validado por schema Zod no boot e
  em teste.
- **Imagens:** `GET /images?q=` no back end consulta Wikimedia Commons API, devolve só URLs (thumb),
  cache em memória (TTL 24h). Cada item de vocabulário tem `imageQuery` + `emoji` de fallback.
- **Etapas da aula:**
  1. *Ver & Ouvir*: cartões imagem + palavra/frase + botão ouvir (TTS); toque para avançar.
  2. *Conversa*: diálogo roteirizado; o app fala a fala do personagem, o aluno escolhe a resposta
     (níveis avançados: pode falar; comparação tolerante normalizada).
  3. *Quiz*: 4–6 questões (imagem→palavra, áudio→imagem, completar frase), só sobre o que a aula ensinou.
- **Gamificação leve:** XP, estrelas por aula (≥60% 1★, ≥80% 2★, 100% 3★), sequência de dias.
- **Projeto:** `/home/gui/StudioProjects/OhMyEnglish/{app,backend,docs}`, git local.

## Deixado ao construtor
Paleta exata, ilustrações de mascote (só ícones/emoji), copy fino, quantidade de aulas além de 2 por trilha.
