import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/features/lesson/domain/lesson.dart';
import 'package:ohmyenglish/features/lesson/domain/lesson_session.dart';

Map<String, dynamic> rawFixture() =>
    jsonDecode(File('test/fixtures/lesson_basics_01.json').readAsStringSync())
        as Map<String, dynamic>;

Lesson loadLesson() => Lesson.fromJson(rawFixture());

/// Escolha correta de um nó, lida do próprio JSON.
String correctChoiceId(LessonSession s) =>
    s.currentNode.choices.firstWhere((c) => c.correct).id;

LessonSession toDialogue(LessonSession s) {
  while (s.phase == LessonPhase.learn) {
    s = s.nextCard();
  }
  return s;
}

LessonSession toQuiz(LessonSession s) {
  s = toDialogue(s);
  while (s.phase == LessonPhase.dialogue) {
    s = s.chooseOption(correctChoiceId(s));
  }
  return s;
}

void main() {
  group('Lesson.fromJson', () {
    test('lê a fixture completa', () {
      final l = loadLesson();
      expect(l.id, 'basics-01');
      expect(l.vocab, hasLength(6));
      expect(l.quiz, hasLength(5));
      expect(l.quiz[1].type, QuizType.audioToImage);
      expect(l.dialogue!.nodes, hasLength(3));
      expect(l.speakingEnabled, isFalse);
    });
    test('campo ausente lança FormatException citando o campo', () {
      final raw = rawFixture()..remove('title');
      expect(
        () => Lesson.fromJson(raw),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('title'))),
      );
    });
    test('campo aninhado ausente também', () {
      final raw = rawFixture();
      (raw['vocab'] as List).first.remove('imageQuery');
      expect(
        () => Lesson.fromJson(raw),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('imageQuery'))),
      );
    });
    test('tipo de questão desconhecido lança FormatException', () {
      final raw = rawFixture();
      (raw['quiz'] as List).first['type'] = 'banana';
      expect(() => Lesson.fromJson(raw), throwsFormatException);
    });
  });

  group('LessonSession', () {
    test('começa em learn no índice 0', () {
      final s = LessonSession.start(loadLesson());
      expect(s.phase, LessonPhase.learn);
      expect(s.learnIndex, 0);
      expect(s.progress, 0);
    });

    test('6 cards levam ao diálogo no nó inicial', () {
      var s = LessonSession.start(loadLesson());
      for (var i = 0; i < 5; i++) {
        s = s.nextCard();
        expect(s.phase, LessonPhase.learn);
      }
      s = s.nextCard();
      expect(s.phase, LessonPhase.dialogue);
      expect(s.currentNodeId, 'n1');
      expect(s.currentNode.id, 'n1');
    });

    test('escolha errada mantém o nó, dá feedback e conta erro', () {
      var s = toDialogue(LessonSession.start(loadLesson()));
      s = s.chooseOption('n1c2');
      expect(s.currentNodeId, 'n1');
      expect(s.dialogueMistakes, 1);
      expect(s.lastFeedback!.correct, isFalse);
      expect(s.lastFeedback!.feedbackPt, contains('livro'));
      s = s.chooseOption('n1c3');
      expect(s.dialogueMistakes, 2);
    });

    test('escolha correta avança; END leva ao quiz', () {
      var s = toDialogue(LessonSession.start(loadLesson()));
      s = s.chooseOption('n1c1');
      expect(s.currentNodeId, 'n2');
      expect(s.lastFeedback!.correct, isTrue);
      s = s.chooseOption('n2c2');
      expect(s.currentNodeId, 'n3');
      s = s.chooseOption('n3c2');
      expect(s.phase, LessonPhase.quiz);
      expect(s.quizIndex, 0);
      expect(s.currentQuestion.id, 'q1');
    });

    test('escolha inexistente lança ArgumentError', () {
      final s = toDialogue(LessonSession.start(loadLesson()));
      expect(() => s.chooseOption('zzz'), throwsArgumentError);
    });

    test('tudo certo no quiz → finished com correctCount == 5', () {
      var s = toQuiz(LessonSession.start(loadLesson()));
      while (s.phase == LessonPhase.quiz) {
        s = s.answerQuiz(s.currentQuestion.answer);
      }
      expect(s.phase, LessonPhase.finished);
      expect(s.correctCount, 5);
      expect(s.answers.keys, ['q1', 'q2', 'q3', 'q4', 'q5']);
      expect(s.progress, 1);
    });

    test('respostas erradas não contam', () {
      var s = toQuiz(LessonSession.start(loadLesson()));
      var i = 0;
      while (s.phase == LessonPhase.quiz) {
        s = s.answerQuiz(i++ == 0 ? 'errada' : s.currentQuestion.answer);
      }
      expect(s.correctCount, 4);
    });

    test('progress cresce monotonicamente de 0 a 1', () {
      var s = LessonSession.start(loadLesson());
      final values = <double>[s.progress];
      while (s.phase == LessonPhase.learn) {
        s = s.nextCard();
        values.add(s.progress);
      }
      s = s.chooseOption('n1c2'); // erro não faz progresso andar
      values.add(s.progress);
      while (s.phase == LessonPhase.dialogue) {
        s = s.chooseOption(correctChoiceId(s));
        values.add(s.progress);
      }
      while (s.phase == LessonPhase.quiz) {
        s = s.answerQuiz(s.currentQuestion.answer);
        values.add(s.progress);
      }
      expect(values.first, 0);
      expect(values.last, 1);
      for (var i = 1; i < values.length; i++) {
        expect(values[i], greaterThanOrEqualTo(values[i - 1]), reason: '$i');
      }
      expect(values.every((v) => v >= 0 && v <= 1), isTrue);
    });

    test('chamadas em fase errada lançam StateError', () {
      final s = LessonSession.start(loadLesson());
      expect(() => s.answerQuiz('x'), throwsStateError);
      expect(() => s.chooseOption('n1c1'), throwsStateError);
      expect(() => s.currentNode, throwsStateError);
      expect(() => s.currentQuestion, throwsStateError);
      final d = toDialogue(s);
      expect(d.nextCard, throwsStateError);
      expect(() => d.answerQuiz('x'), throwsStateError);
      final q = toQuiz(s);
      expect(() => q.chooseOption('n1c1'), throwsStateError);
      var f = q;
      while (f.phase == LessonPhase.quiz) {
        f = f.answerQuiz(f.currentQuestion.answer);
      }
      expect(() => f.answerQuiz('x'), throwsStateError);
      expect(f.nextCard, throwsStateError);
    });

    test('é imutável: operações devolvem nova sessão', () {
      final s = LessonSession.start(loadLesson());
      final n = s.nextCard();
      expect(s.learnIndex, 0);
      expect(n.learnIndex, 1);
    });
  });
}
