import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/speech/stt_service.dart';
import 'package:ohmyenglish/core/speech/tts_service.dart';
import 'package:ohmyenglish/core/theme/app_theme.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/images/data/image_repository.dart';
import 'package:ohmyenglish/features/lesson/data/lesson_repository.dart';
import 'package:ohmyenglish/features/lesson/domain/lesson.dart';
import 'package:ohmyenglish/features/lesson/presentation/lesson_screen.dart';
import 'package:ohmyenglish/features/tracks/data/tracks_repository.dart';

import '../../helpers/fakes.dart';

Map<String, dynamic> rawLesson() =>
    jsonDecode(File('test/fixtures/lesson_basics_01.json').readAsStringSync())
        as Map<String, dynamic>;

class FakeTts implements TtsService {
  final spoken = <String>[];
  @override
  Future<void> speak(String text) async => spoken.add(text);
  @override
  Future<void> stop() async {}
}

class FakeStt implements SttService {
  FakeStt({this.isAvailable = true, this.heard});
  bool isAvailable;
  String? heard;
  @override
  Future<bool> available() async => isAvailable;
  @override
  Future<String?> listenOnce({Duration timeout = const Duration(seconds: 8)}) async =>
      heard;
  @override
  Future<void> cancel() async {}
}

class FakeLessonRepository implements LessonRepository {
  FakeLessonRepository(this.raw);
  final Map<String, dynamic> raw;
  final completeCalls = <Map<String, String>>[];
  final tzCalls = <int>[];
  int failures = 0;
  String? unlocked = 'basics-02';

  @override
  Future<Lesson> lesson(String id) async => Lesson.fromJson(raw);

  @override
  Future<LessonResult> complete(
    String id,
    Map<String, String> answers,
    int tzOffsetMinutes,
  ) async {
    completeCalls.add(Map.of(answers));
    tzCalls.add(tzOffsetMinutes);
    if (failures > 0) {
      failures--;
      throw const NetworkException();
    }
    return LessonResult(
      correct: 5,
      total: 5,
      stars: 3,
      xpEarned: 65,
      totalXp: 65,
      streak: 1,
      unlockedLessonId: unlocked,
    );
  }
}

class Harness {
  Harness({Map<String, dynamic>? raw, String? heard, bool sttAvailable = true})
      : repo = FakeLessonRepository(raw ?? rawLesson()),
        stt = FakeStt(isAvailable: sttAvailable, heard: heard);

  final FakeLessonRepository repo;
  final FakeTts tts = FakeTts();
  final FakeStt stt;
  final tracks = FakeTracksRepository();
  final auth = FakeAuthRepository(hasTokenValue: true);
  late GoRouter router;

  Future<void> pump(WidgetTester tester) async {
    router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
        GoRoute(
          path: '/tracks/:id',
          builder: (_, s) => Text('TRACK ${s.pathParameters['id']}'),
        ),
        GoRoute(
          path: '/lessons/:id',
          builder: (_, s) => LessonScreen(lessonId: s.pathParameters['id']!),
        ),
      ],
    );
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final overrides = <Override>[
      lessonRepositoryProvider.overrideWithValue(repo),
      ttsProvider.overrideWithValue(tts),
      sttProvider.overrideWithValue(stt),
      tracksRepositoryProvider.overrideWithValue(tracks),
      authRepositoryProvider.overrideWithValue(auth),
      imageSearchProvider.overrideWith((ref, q) async => <ImageHit>[]),
    ];
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutoRetry,
        overrides: overrides,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
          builder: (context, child) => Consumer(
            // mantém o progresso "ouvido", como a Home faria
            builder: (context, ref, _) {
              ref.watch(progressProvider);
              return child!;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.push('/lessons/basics-01');
    await tester.pumpAndSettle();
  }
}

Lesson lessonOf(Harness h) => Lesson.fromJson(h.repo.raw);

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> playLearn(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tapText(tester, 'Próximo');
  }
  await tapText(tester, 'Ir para a conversa');
}

Future<void> playDialogue(WidgetTester tester, Lesson lesson) async {
  var nodeId = lesson.dialogue!.startNodeId;
  while (nodeId != Choice.end) {
    final choice =
        lesson.dialogue!.node(nodeId).choices.firstWhere((c) => c.correct);
    await tapText(tester, choice.text);
    await tapText(tester, 'Continuar');
    nodeId = choice.next;
  }
}

Future<void> playQuiz(WidgetTester tester, Lesson lesson) async {
  for (final q in lesson.quiz) {
    if (q.type == QuizType.audioToImage) {
      final f = find.byKey(Key('quiz-option-${q.answer}'));
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    } else {
      await tapText(tester, q.answer);
    }
    await tapText(tester, 'Continuar');
  }
}

void main() {
  testWidgets('fluxo completo chega ao resultado e envia 5 respostas uma vez',
      (tester) async {
    final h = Harness();
    await h.pump(tester);
    await playLearn(tester);
    await playDialogue(tester, lessonOf(h));
    await playQuiz(tester, lessonOf(h));

    expect(h.repo.completeCalls, hasLength(1));
    expect(h.repo.completeCalls.single, {
      'q1': 'hey',
      'q2': 'v5',
      'q3': 'not much',
      'q4': 'take care',
      'q5': "how's it going",
    });
    expect(h.repo.tzCalls.single, DateTime.now().timeZoneOffset.inMinutes);
    expect(find.text('Você acertou 5 de 5'), findsOneWidget);
    expect(find.text('+65 XP'), findsOneWidget);
    expect(find.text('Próxima lição'), findsOneWidget);
    expect(find.text('Voltar à trilha'), findsOneWidget);
    expect(find.text('Refazer'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(3));
  });

  testWidgets('após sucesso invalida progresso, trilha e recarrega o usuário',
      (tester) async {
    final h = Harness();
    await h.pump(tester);
    final progressBefore = h.tracks.progressCalls;
    await playLearn(tester);
    await playDialogue(tester, lessonOf(h));
    final meBefore = h.auth.meCalls;
    await playQuiz(tester, lessonOf(h));
    expect(h.tracks.progressCalls, progressBefore + 1);
    expect(h.auth.meCalls, greaterThan(meBefore));
  });

  testWidgets('TTS fala o termo do 1º card; significado só após tocar',
      (tester) async {
    final h = Harness();
    await h.pump(tester);
    expect(h.tts.spoken.first, 'hey');
    expect(find.text('oi / e aí'), findsNothing);
    await tapText(tester, 'Mostrar significado');
    expect(find.text('oi / e aí'), findsOneWidget);
    // próximo card volta a esconder e fala o novo termo
    await tapText(tester, 'Próximo');
    expect(find.text('e aí? / qual é a boa?'), findsNothing);
    expect(h.tts.spoken, contains("what's up"));
  });

  testWidgets('botão 🔊 repete a fala', (tester) async {
    final h = Harness();
    await h.pump(tester);
    final before = h.tts.spoken.length;
    await tester.tap(find.byTooltip('Ouvir de novo'));
    await tester.pump();
    expect(h.tts.spoken.length, before + 1);
  });

  testWidgets('escolha errada mostra feedback e permanece no nó',
      (tester) async {
    final h = Harness();
    await h.pump(tester);
    await playLearn(tester);
    await tapText(tester, 'I am twenty years old.');
    expect(find.textContaining('não pergunta idade'), findsOneWidget);
    expect(find.text('Continuar'), findsNothing);
    // ainda pode escolher a correta
    await tapText(tester, 'Hey! Not much, you?');
    expect(find.text('Continuar'), findsOneWidget);
    expect(find.textContaining('resposta casual padrão'), findsOneWidget);
  });

  testWidgets('sem speakingEnabled não há botão de falar', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await playLearn(tester);
    expect(find.text('Falar'), findsNothing);
  });

  group('com speakingEnabled', () {
    Map<String, dynamic> speaking() {
      final raw = rawLesson()..['speakingEnabled'] = true..['level'] = 2;
      final node = (raw['dialogue']['nodes'] as List).first as Map;
      (node['choices'] as List).first['text'] = "I'm good";
      return raw;
    }

    testWidgets('STT "im good" marca a escolha correspondente', (tester) async {
      final h = Harness(raw: speaking(), heard: 'im good');
      await h.pump(tester);
      await playLearn(tester);
      await tapText(tester, 'Falar');
      expect(find.textContaining('resposta casual padrão'), findsOneWidget);
      expect(find.text('Continuar'), findsOneWidget);
    });

    testWidgets('fala com gramática errada pede a frase inteira',
        (tester) async {
      final h = Harness(raw: speaking(), heard: 'I is good');
      await h.pump(tester);
      await playLearn(tester);
      await tapText(tester, 'Falar');
      expect(find.text('Quase! Tente falar a frase inteira.'), findsOneWidget);
      expect(find.text('Continuar'), findsNothing);
    });

    testWidgets('fala irreconhecível mostra aviso e nada é marcado',
        (tester) async {
      final h = Harness(raw: speaking(), heard: 'purple banana');
      await h.pump(tester);
      await playLearn(tester);
      await tapText(tester, 'Falar');
      expect(
        find.text('Não entendi, tente de novo ou toque numa opção.'),
        findsOneWidget,
      );
      expect(find.text('Continuar'), findsNothing);
    });

    testWidgets('STT nulo (nada ouvido) mostra o mesmo aviso', (tester) async {
      final h = Harness(raw: speaking(), heard: null);
      await h.pump(tester);
      await playLearn(tester);
      await tapText(tester, 'Falar');
      expect(find.textContaining('Não entendi'), findsOneWidget);
    });

    testWidgets('STT indisponível esconde o botão', (tester) async {
      final h = Harness(raw: speaking(), sttAvailable: false);
      await h.pump(tester);
      await playLearn(tester);
      expect(find.text('Falar'), findsNothing);
    });
  });

  testWidgets('falha no envio: "Tentar de novo" reenvia as mesmas respostas',
      (tester) async {
    final h = Harness();
    h.repo.failures = 1;
    await h.pump(tester);
    await playLearn(tester);
    await playDialogue(tester, lessonOf(h));
    await playQuiz(tester, lessonOf(h));

    expect(h.repo.completeCalls, hasLength(1));
    expect(find.text('Tentar de novo'), findsOneWidget);
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    expect(find.text('Você acertou 5 de 5'), findsNothing);
    expect(find.textContaining('4 de 5'), findsNothing);

    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(h.repo.completeCalls, hasLength(2));
    expect(h.repo.completeCalls[1], h.repo.completeCalls[0]);
    expect(find.text('Você acertou 5 de 5'), findsOneWidget);
  });

  testWidgets('"Voltar à trilha" vai para a trilha da aula', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await playLearn(tester);
    await playDialogue(tester, lessonOf(h));
    await playQuiz(tester, lessonOf(h));
    await tapText(tester, 'Voltar à trilha');
    expect(find.text('TRACK basics'), findsOneWidget);
  });

  testWidgets('"Próxima lição" abre a lição desbloqueada', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await playLearn(tester);
    await playDialogue(tester, lessonOf(h));
    await playQuiz(tester, lessonOf(h));
    await tapText(tester, 'Próxima lição');
    expect(h.router.state.matchedLocation, '/lessons/basics-02');
  });

  testWidgets('sem unlockedLessonId não mostra "Próxima lição"', (tester) async {
    final h = Harness();
    h.repo.unlocked = null;
    await h.pump(tester);
    await playLearn(tester);
    await playDialogue(tester, lessonOf(h));
    await playQuiz(tester, lessonOf(h));
    expect(find.text('Próxima lição'), findsNothing);
    expect(find.text('Voltar à trilha'), findsOneWidget);
  });

  testWidgets('"Refazer" reinicia a aula no primeiro card', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await playLearn(tester);
    await playDialogue(tester, lessonOf(h));
    await playQuiz(tester, lessonOf(h));
    await tapText(tester, 'Refazer');
    expect(find.text('Mostrar significado'), findsOneWidget);
    expect(find.text('hey'), findsWidgets);
  });

  testWidgets('quiz: resposta errada mostra o gabarito e conta como erro',
      (tester) async {
    final h = Harness();
    await h.pump(tester);
    await playLearn(tester);
    await playDialogue(tester, lessonOf(h));
    // q1 errada
    await tapText(tester, 'see ya');
    expect(find.text('Quase! A resposta certa é "hey".'), findsOneWidget);
    await tapText(tester, 'Continuar');
    // resto certo
    final lesson = lessonOf(h);
    for (final q in lesson.quiz.skip(1)) {
      if (q.type == QuizType.audioToImage) {
        final f = find.byKey(Key('quiz-option-${q.answer}'));
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      } else {
        await tapText(tester, q.answer);
      }
      await tapText(tester, 'Continuar');
    }
    expect(h.repo.completeCalls.single['q1'], 'see ya');
  });

  testWidgets('quiz de áudio toca o termo da questão', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await playLearn(tester);
    await playDialogue(tester, lessonOf(h));
    await tapText(tester, 'hey');
    await tapText(tester, 'Continuar');
    expect(h.tts.spoken.last, 'see ya'); // q2: v5
    expect(find.byKey(const Key('quiz-option-v1')), findsOneWidget);
    expect(find.byKey(const Key('quiz-option-v6')), findsOneWidget);
  });

  testWidgets('fechar pede confirmação; "Continuar aula" mantém', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await tester.tap(find.byTooltip('Sair da aula'));
    await tester.pumpAndSettle();
    expect(find.text('Sair da aula?'), findsOneWidget);
    expect(
      find.text('Seu progresso nesta aula será perdido.'),
      findsOneWidget,
    );
    await tapText(tester, 'Continuar aula');
    expect(find.text('Mostrar significado'), findsOneWidget);
    expect(find.text('HOME'), findsNothing);
  });

  testWidgets('fechar e confirmar "Sair" volta à tela anterior', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await tester.tap(find.byTooltip('Sair da aula'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Sair');
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('erro ao carregar a aula mostra "Tentar de novo"', (tester) async {
    final h = Harness(raw: {'id': 'basics-01'}); // JSON inválido
    await h.pump(tester);
    expect(find.text('Tentar de novo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
