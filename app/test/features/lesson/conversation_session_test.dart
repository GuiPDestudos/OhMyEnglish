import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/features/lesson/domain/lesson.dart';
import 'package:ohmyenglish/features/lesson/domain/lesson_session.dart';

import '../../helpers/conversation_fixture.dart';

LessonSession start({bool withVocab = false}) => LessonSession.start(
      Lesson.fromJson(conversationLesson(withVocab: withVocab)),
    );

void main() {
  test('lê a aula de conversação sem diálogo nem quiz', () {
    final l = Lesson.fromJson(conversationLesson());
    expect(l.kind, LessonKind.conversation);
    expect(l.dialogue, isNull);
    expect(l.quiz, isEmpty);
    expect(l.conversation!.turns, hasLength(2));
  });

  test('learn → conversation → finished, sem quiz', () {
    var s = start(withVocab: true);
    expect(s.phase, LessonPhase.learn);
    expect(s.progress, 0);
    s = s.nextCard();
    expect(s.phase, LessonPhase.conversation);
    expect(s.currentTurn.id, 't1');
    s = s.attemptTurn('yes I do').nextTurn();
    expect(s.currentTurn.id, 't2');
    expect(s.attempts, 0);
    expect(s.lastGrade, isNull);
    expect(s.progress, closeTo(2 / 3, 1e-9));
    s = s.attemptTurn('my name is Ana').nextTurn();
    expect(s.phase, LessonPhase.finished);
    expect(s.progress, 1);
    expect(s.answers, {'t1': 'yes I do', 't2': 'my name is Ana'});
    expect(s.correctCount, 2);
  });

  test('três erros encerram a fala e mandam a última transcrição', () {
    var s = start().attemptTurn('I has a reservation');
    expect(s.turnResolved, isFalse);
    expect(s.nextTurn, throwsStateError);
    s = s.attemptTurn('banana').attemptTurn('purple');
    expect(s.attempts, maxSpeechAttempts);
    expect(s.turnResolved, isTrue);
    expect(s.attemptTurn('yes I do').answers['t1'], 'purple');
    expect(s.nextTurn().correctCount, 0);
  });

  test('nada dito não gasta tentativa', () {
    final s = start();
    expect(s.attemptTurn('   '), same(s));
    expect(s.attemptTurn('um, uh'), same(s));
  });
}
