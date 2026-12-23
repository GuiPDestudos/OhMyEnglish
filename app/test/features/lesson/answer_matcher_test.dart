import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/features/lesson/domain/answer_matcher.dart';

void main() {
  group('normalize', () {
    test('minúsculas, pontuação, espaços e contrações', () {
      expect(
        AnswerMatcher.normalize("  Hey,   WHAT'S up?! "),
        'hey what is up',
      );
    });
    test('apóstrofo tipográfico e contrações comuns', () {
      expect(AnswerMatcher.normalize('I’m good'), 'i am good');
      expect(AnswerMatcher.normalize("You're late"), 'you are late');
      expect(AnswerMatcher.normalize("I can't"), 'i can not');
      expect(AnswerMatcher.normalize("I won't"), 'i will not');
      expect(AnswerMatcher.normalize("Let's go"), 'let us go');
      expect(AnswerMatcher.normalize("I'll try"), 'i will try');
      expect(AnswerMatcher.normalize("it's fine, don't worry"),
          'it is fine do not worry');
      expect(AnswerMatcher.normalize('im good'), 'i am good');
    });
    test('só pontuação vira vazio', () {
      expect(AnswerMatcher.normalize('?!...'), '');
    });
  });

  group('matches', () {
    test('variações de resposta falada', () {
      expect(AnswerMatcher.matches("I'm good", 'im good.'), isTrue);
      expect(AnswerMatcher.matches('I am good', 'I’m good'), isTrue);
      expect(AnswerMatcher.matches("what's up", 'whats up'), isTrue);
      expect(AnswerMatcher.matches('ship it', 'shipit'), isTrue);
      expect(AnswerMatcher.matches('HEY!', 'hey'), isTrue);
    });
    test('respostas diferentes não casam', () {
      expect(AnswerMatcher.matches('see ya', 'see you'), isFalse);
      expect(AnswerMatcher.matches('', 'hey'), isFalse);
      expect(AnswerMatcher.matches('hey', ''), isFalse);
      expect(AnswerMatcher.matches('', ''), isFalse);
      expect(AnswerMatcher.matches('I like blue', 'Pretty good, just busy'),
          isFalse);
    });
    test('threshold configurável', () {
      expect(AnswerMatcher.matches('see ya', 'see you', threshold: 0.7), isTrue);
    });
    test('similarity é simétrica e entre 0 e 1', () {
      final a = AnswerMatcher.similarity('kitten', 'sitting');
      expect(a, AnswerMatcher.similarity('sitting', 'kitten'));
      expect(a, inInclusiveRange(0, 1));
      expect(AnswerMatcher.similarity('abc', 'abc'), 1);
    });
  });
}
