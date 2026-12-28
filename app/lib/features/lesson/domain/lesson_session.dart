import 'lesson.dart';
import 'speech_grader.dart';

enum LessonPhase { learn, dialogue, conversation, quiz, finished }

/// Tentativas por fala na aula de conversação.
const maxSpeechAttempts = 3;

class ChoiceFeedback {
  const ChoiceFeedback({required this.correct, required this.feedbackPt});
  final bool correct;
  final String feedbackPt;
}

/// Máquina de estados imutável da aula: Ver & Ouvir → Conversa → Quiz, ou
/// Ver & Ouvir → Conversação (aulas em que o aluno responde falando).
class LessonSession {
  const LessonSession._({
    required this.lesson,
    required this.phase,
    required this.learnIndex,
    required this.currentNodeId,
    required this.lastFeedback,
    required this.dialogueMistakes,
    required this.quizIndex,
    required this.answers,
    required this.turnIndex,
    required this.attempts,
    required this.lastGrade,
    required this.lastHeard,
  });

  factory LessonSession.start(Lesson lesson) => LessonSession._(
        lesson: lesson,
        phase: lesson.vocab.isEmpty ? _afterLearn(lesson) : LessonPhase.learn,
        learnIndex: 0,
        currentNodeId:
            lesson.vocab.isEmpty ? lesson.dialogue?.startNodeId : null,
        lastFeedback: null,
        dialogueMistakes: 0,
        quizIndex: 0,
        answers: const {},
        turnIndex: 0,
        attempts: 0,
        lastGrade: null,
        lastHeard: null,
      );

  static LessonPhase _afterLearn(Lesson lesson) =>
      lesson.kind == LessonKind.conversation
          ? LessonPhase.conversation
          : LessonPhase.dialogue;

  final Lesson lesson;
  final LessonPhase phase;
  final int learnIndex;
  final String? currentNodeId;
  final ChoiceFeedback? lastFeedback;
  final int dialogueMistakes;
  final int quizIndex;
  final Map<String, String> answers;

  /// Fala atual da conversação.
  final int turnIndex;

  /// Tentativas já feitas na fala atual, com a última correção.
  final int attempts;
  final SpeechGrade? lastGrade;
  final String? lastHeard;

  /// A fala atual acabou: acertou ou gastou as tentativas.
  bool get turnResolved =>
      (lastGrade?.exact ?? false) || attempts >= maxSpeechAttempts;

  LessonSession copyWith({
    LessonPhase? phase,
    int? learnIndex,
    String? currentNodeId,
    ChoiceFeedback? lastFeedback,
    bool clearFeedback = false,
    int? dialogueMistakes,
    int? quizIndex,
    Map<String, String>? answers,
    int? turnIndex,
    int? attempts,
    SpeechGrade? lastGrade,
    String? lastHeard,
    bool clearAttempts = false,
  }) =>
      LessonSession._(
        lesson: lesson,
        phase: phase ?? this.phase,
        learnIndex: learnIndex ?? this.learnIndex,
        currentNodeId: currentNodeId ?? this.currentNodeId,
        lastFeedback: clearFeedback ? null : (lastFeedback ?? this.lastFeedback),
        dialogueMistakes: dialogueMistakes ?? this.dialogueMistakes,
        quizIndex: quizIndex ?? this.quizIndex,
        answers: answers ?? this.answers,
        turnIndex: turnIndex ?? this.turnIndex,
        attempts: clearAttempts ? 0 : (attempts ?? this.attempts),
        lastGrade: clearAttempts ? null : (lastGrade ?? this.lastGrade),
        lastHeard: clearAttempts ? null : (lastHeard ?? this.lastHeard),
      );

  void _require(LessonPhase expected, String op) {
    if (phase != expected) {
      throw StateError('$op só é válido na fase $expected (atual: $phase)');
    }
  }

  Vocab get currentVocab {
    _require(LessonPhase.learn, 'currentVocab');
    return lesson.vocab[learnIndex];
  }

  DialogueNode get currentNode {
    _require(LessonPhase.dialogue, 'currentNode');
    return lesson.dialogue!.node(currentNodeId!);
  }

  ConversationTurn get currentTurn {
    _require(LessonPhase.conversation, 'currentTurn');
    return lesson.conversation!.turns[turnIndex];
  }

  QuizQuestion get currentQuestion {
    _require(LessonPhase.quiz, 'currentQuestion');
    return lesson.quiz[quizIndex];
  }

  LessonSession nextCard() {
    _require(LessonPhase.learn, 'nextCard');
    final next = learnIndex + 1;
    if (next >= lesson.vocab.length) {
      return copyWith(
        phase: _afterLearn(lesson),
        learnIndex: lesson.vocab.length,
        currentNodeId: lesson.dialogue?.startNodeId,
      );
    }
    return copyWith(learnIndex: next);
  }

  LessonSession chooseOption(String choiceId) {
    _require(LessonPhase.dialogue, 'chooseOption');
    final choice = currentNode.choices.firstWhere(
      (c) => c.id == choiceId,
      orElse: () =>
          throw ArgumentError.value(choiceId, 'choiceId', 'não existe neste nó'),
    );
    final feedback = ChoiceFeedback(
      correct: choice.correct,
      feedbackPt: choice.feedbackPt,
    );
    if (!choice.correct) {
      return copyWith(
        lastFeedback: feedback,
        dialogueMistakes: dialogueMistakes + 1,
      );
    }
    if (choice.next == Choice.end) {
      return copyWith(
        phase: lesson.quiz.isEmpty ? LessonPhase.finished : LessonPhase.quiz,
        lastFeedback: feedback,
        quizIndex: 0,
      );
    }
    return copyWith(currentNodeId: choice.next, lastFeedback: feedback);
  }

  LessonSession answerQuiz(String value) {
    _require(LessonPhase.quiz, 'answerQuiz');
    final q = currentQuestion;
    final next = quizIndex + 1;
    return copyWith(
      answers: {...answers, q.id: value},
      quizIndex: next,
      phase: next >= lesson.quiz.length ? LessonPhase.finished : LessonPhase.quiz,
    );
  }

  /// Corrige uma fala (dita ou digitada). Sem nenhuma palavra, ou com a fala
  /// já encerrada, nada muda e nenhuma tentativa é gasta.
  LessonSession attemptTurn(String heard) {
    _require(LessonPhase.conversation, 'attemptTurn');
    if (turnResolved || speechTokens(heard).isEmpty) return this;
    final turn = currentTurn;
    final text = heard.trim();
    return copyWith(
      attempts: attempts + 1,
      lastGrade: gradeSpeech(text, turn.answers),
      lastHeard: text,
      // O servidor recebe sempre a última transcrição.
      answers: {...answers, turn.id: text},
    );
  }

  LessonSession nextTurn() {
    _require(LessonPhase.conversation, 'nextTurn');
    if (!turnResolved) throw StateError('A fala atual ainda não terminou');
    final next = turnIndex + 1;
    return copyWith(
      turnIndex: next,
      clearAttempts: true,
      phase: next >= lesson.conversation!.turns.length
          ? LessonPhase.finished
          : LessonPhase.conversation,
    );
  }

  int get correctCount {
    final talk = lesson.conversation;
    if (talk != null) {
      return talk.turns
          .where((t) => gradeSpeech(answers[t.id] ?? '', t.answers).exact)
          .length;
    }
    return lesson.quiz.where((q) => answers[q.id] == q.answer).length;
  }

  /// Ids dos nós percorridos seguindo só escolhas corretas (com guarda de ciclo).
  List<String> get _correctPath {
    final path = <String>[];
    final dialogue = lesson.dialogue;
    if (dialogue == null) return path;
    var id = dialogue.startNodeId;
    while (!path.contains(id)) {
      final node = dialogue.nodes.where((n) => n.id == id).firstOrNull;
      if (node == null) break;
      path.add(id);
      final c = node.choices.where((c) => c.correct).firstOrNull;
      if (c == null || c.next == Choice.end) break;
      id = c.next;
    }
    return path;
  }

  /// Progresso 0..1 somando as fases; erros no diálogo ou na fala não o alteram.
  double get progress {
    final path = _correctPath;
    final total = lesson.vocab.length +
        path.length +
        lesson.quiz.length +
        (lesson.conversation?.turns.length ?? 0);
    if (total == 0) return 1;
    final done = switch (phase) {
      LessonPhase.learn => learnIndex,
      LessonPhase.dialogue =>
        lesson.vocab.length + path.indexOf(currentNodeId!).clamp(0, path.length),
      LessonPhase.conversation => lesson.vocab.length + turnIndex,
      LessonPhase.quiz => lesson.vocab.length + path.length + quizIndex,
      LessonPhase.finished => total,
    };
    return (done / total).clamp(0.0, 1.0);
  }
}
