import 'lesson.dart';

enum LessonPhase { learn, dialogue, quiz, finished }

class ChoiceFeedback {
  const ChoiceFeedback({required this.correct, required this.feedbackPt});
  final bool correct;
  final String feedbackPt;
}

/// Máquina de estados imutável da aula: Ver & Ouvir → Conversa → Quiz.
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
  });

  factory LessonSession.start(Lesson lesson) => LessonSession._(
        lesson: lesson,
        phase: lesson.vocab.isEmpty ? LessonPhase.dialogue : LessonPhase.learn,
        learnIndex: 0,
        currentNodeId:
            lesson.vocab.isEmpty ? lesson.dialogue.startNodeId : null,
        lastFeedback: null,
        dialogueMistakes: 0,
        quizIndex: 0,
        answers: const {},
      );

  final Lesson lesson;
  final LessonPhase phase;
  final int learnIndex;
  final String? currentNodeId;
  final ChoiceFeedback? lastFeedback;
  final int dialogueMistakes;
  final int quizIndex;
  final Map<String, String> answers;

  LessonSession copyWith({
    LessonPhase? phase,
    int? learnIndex,
    String? currentNodeId,
    ChoiceFeedback? lastFeedback,
    bool clearFeedback = false,
    int? dialogueMistakes,
    int? quizIndex,
    Map<String, String>? answers,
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
    return lesson.dialogue.node(currentNodeId!);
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
        phase: LessonPhase.dialogue,
        learnIndex: lesson.vocab.length,
        currentNodeId: lesson.dialogue.startNodeId,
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

  int get correctCount => lesson.quiz
      .where((q) => answers[q.id] == q.answer)
      .length;

  /// Ids dos nós percorridos seguindo só escolhas corretas (com guarda de ciclo).
  List<String> get _correctPath {
    final path = <String>[];
    var id = lesson.dialogue.startNodeId;
    while (!path.contains(id)) {
      final node = lesson.dialogue.nodes.where((n) => n.id == id).firstOrNull;
      if (node == null) break;
      path.add(id);
      final c = node.choices.where((c) => c.correct).firstOrNull;
      if (c == null || c.next == Choice.end) break;
      id = c.next;
    }
    return path;
  }

  /// Progresso 0..1 somando as três fases; erros no diálogo não o alteram.
  double get progress {
    final path = _correctPath;
    final total = lesson.vocab.length + path.length + lesson.quiz.length;
    if (total == 0) return 1;
    final done = switch (phase) {
      LessonPhase.learn => learnIndex,
      LessonPhase.dialogue =>
        lesson.vocab.length + path.indexOf(currentNodeId!).clamp(0, path.length),
      LessonPhase.quiz => lesson.vocab.length + path.length + quizIndex,
      LessonPhase.finished => total,
    };
    return (done / total).clamp(0.0, 1.0);
  }
}
