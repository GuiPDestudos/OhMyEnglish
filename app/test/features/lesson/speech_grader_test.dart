import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/features/lesson/domain/speech_grader.dart';

void main() {
  final vectors = (jsonDecode(
    File('test/fixtures/speech-vectors.json').readAsStringSync(),
  ) as List)
      .cast<Map<String, dynamic>>();

  group('gradeSpeech (vetores compartilhados com o back end)', () {
    for (final v in vectors) {
      test(v['name'] as String, () {
        final g = gradeSpeech(
          v['heard'] as String,
          (v['answers'] as List).cast<String>(),
        );
        expect(g.exact, v['exact']);
        expect(g.close, v['close']);
        expect(g.score, closeTo(v['score'] as num, 1e-9));
        expect(g.bestAnswer, v['bestAnswer']);
        if (v['skipDetail'] != true) {
          expect(
            [for (final w in g.words) if (!w.ok) w.text],
            v['missing'],
          );
          expect(g.extras, v['extras']);
        }
      });
    }
  });

  test('speechTokens: nada além de hesitação é vazio', () {
    expect(speechTokens('  um, uh... '), isEmpty);
    expect(speechTokens("I can't, 30 ok"), [
      'i', 'can', 'not', 'thirty', 'okay', //
    ]);
  });
}
