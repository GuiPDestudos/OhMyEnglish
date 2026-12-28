import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/features/lesson/domain/lesson.dart';
import 'package:ohmyenglish/features/lesson/domain/speech_grader.dart';

/// Conteúdo real do back end; o teste é pulado fora do repositório completo.
void main() {
  final dir = Directory('../backend/content/lessons');

  test(
    'todas as aulas carregam e cada resposta aceita dá exact',
    () {
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList();
      expect(files, isNotEmpty);
      final failures = <String>[];
      for (final file in files) {
        final Lesson lesson;
        try {
          lesson = Lesson.fromJson(
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
          );
        } catch (e) {
          failures.add('${file.path}: $e');
          continue;
        }
        for (final turn in lesson.conversation?.turns ?? const []) {
          for (final answer in turn.answers) {
            final said = answer.replaceAll('{*}', 'Ana');
            if (!gradeSpeech(said, turn.answers).exact) {
              failures.add('${lesson.id} ${turn.id}: $said');
            }
          }
        }
      }
      expect(failures, isEmpty);
    },
    skip: dir.existsSync() ? false : 'sem ../backend/content/lessons',
  );
}
