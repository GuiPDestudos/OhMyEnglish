# 50 aulas por grupo, aulas de conversação, logo e melhorias — Design

Data: 2026-12-28 · Aprovado pelo usuário em 2026-12-28

## Intenção
Conteúdo suficiente para uso contínuo, prática de fala com correção de verdade e identidade visual própria.
Continua valendo a restrição da v1: **custo zero** (sem IA paga, sem serviços pagos).

## O que muda
1. **50 aulas em cada um dos 5 grupos**: 5 unidades de 10. A 1ª aula de cada unidade está sempre aberta;
   as outras abrem com 1 estrela na anterior. As 10 aulas da v1 continuam com o mesmo id (progresso preservado).
2. **Aulas de conversação** (`kind: "conversation"`): ordens 9 e 10 de cada unidade (10 por grupo). O personagem
   pergunta, o aluno fala (ou digita) **sem ver opções**. Correção palavra por palavra contra várias respostas
   aceitas, mostrando o que faltou. Até 3 tentativas por fala; depois mostra um modelo e segue. Vale estrelas.
3. **Logo**: "Logo principal" (O-boca + hMyEnglish) em splash, login e cadastro; "Ícone do app" no Android e iOS.
   Paleta: lilás `#C7B5FF`, lilás claro `#F1ECFF`, roxo-escuro `#24103F`, coral `#FF4A26`.
4. **Melhorias**: revisão das palavras erradas nos quizzes, meta diária de XP, documentação.

## Anti-metas
Aulas repetidas ou geradas por molde de frase; aceitar gramática errada ("I has a reservation");
travar o aluno sem microfone; inglês formal.

## Abordagens
- Conteúdo: moldes de frases (repetitivo) × JSON completo à mão (verboso, quiz sujeito a erro) ×
  **fonte compacta escrita + script que monta diálogo e quiz** (escolhida).
- Conversa: IA generativa (custo) × modelo local no aparelho (pesado) × **roteiro com várias respostas aceitas** (escolhida).
- Correção: só no servidor (sem retorno imediato) × **app dá o retorno, servidor dá a nota oficial**, com os mesmos
  vetores de teste nos dois lados (escolhida).

## Limites conhecidos
Não é conversa livre: resposta correta fora da lista não é aceita. A avaliação é do texto reconhecido,
não da pronúncia em si. Só erros de quiz entram na revisão.
