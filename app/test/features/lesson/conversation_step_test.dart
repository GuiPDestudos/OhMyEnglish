import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/speech/stt_service.dart';
import 'package:ohmyenglish/core/speech/tts_service.dart';
import 'package:ohmyenglish/core/theme/app_theme.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/images/data/image_repository.dart';
import 'package:ohmyenglish/features/lesson/data/lesson_repository.dart';
import 'package:ohmyenglish/features/lesson/presentation/lesson_screen.dart';
import 'package:ohmyenglish/features/lesson/presentation/steps/conversation_step.dart';
import 'package:ohmyenglish/features/tracks/data/tracks_repository.dart';

import '../../helpers/conversation_fixture.dart';
import '../../helpers/fakes.dart';
import 'lesson_screen_test.dart' show FakeLessonRepository, FakeTts, tapText;

/// Escuta controlada pelo teste: cada chamada consome o próximo item.
class QueueStt implements SttService {
  QueueStt({this.isAvailable = true, this.heard = const []});
  final bool isAvailable;
  List<String?> heard;
  Completer<String?>? pending;
  bool hold = false;
  int cancels = 0;

  @override
  Future<bool> available() async => isAvailable;

  @override
  Future<String?> listenOnce({Duration timeout = const Duration(seconds: 8)}) {
    if (hold) return (pending = Completer<String?>()).future;
    final next = heard.isEmpty ? null : heard.first;
    heard = heard.skip(1).toList();
    return Future.value(next);
  }

  @override
  Future<void> cancel() async {
    cancels++;
    if (pending?.isCompleted == false) pending!.complete(null);
  }
}

Future<(FakeLessonRepository, FakeTts)> pumpLesson(
  WidgetTester tester,
  QueueStt stt, {
  Size size = const Size(420, 1000),
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  final repo = FakeLessonRepository(conversationLesson())..unlocked = null;
  final tts = FakeTts();
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        lessonRepositoryProvider.overrideWithValue(repo),
        sttProvider.overrideWithValue(stt),
        ttsProvider.overrideWithValue(tts),
        tracksRepositoryProvider.overrideWithValue(FakeTracksRepository()),
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(hasTokenValue: true),
        ),
        imageSearchProvider.overrideWith((ref, q) async => <ImageHit>[]),
      ],
      child: MaterialApp(
        theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const LessonScreen(lessonId: 'travel-09'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (repo, tts);
}

/// Nenhuma resposta aceita (nem a modelo) aparece na tela.
void expectNoAnswerVisible() {
  for (final a in ['I have a reservation', 'Yes, I do', 'My name is']) {
    expect(find.textContaining(a), findsNothing, reason: a);
  }
}

Future<void> typeAnswer(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('fala certa avança e envia as transcrições', (tester) async {
    final stt = QueueStt(heard: ['yes I do', 'my name is Ana']);
    final (repo, tts) = await pumpLesson(tester, stt);
    expect(tts.spoken, ['Hi! Do you have a reservation?']);
    expectNoAnswerVisible();
    await tapText(tester, 'Toque para falar');
    expect(find.text('"I do" sozinho já responde.'), findsOneWidget);
    await tapText(tester, 'Continuar');
    expect(tts.spoken.last, 'What is your name?');
    await tapText(tester, 'Toque para falar');
    await tapText(tester, 'Continuar');
    expect(repo.completeCalls.single, {
      't1': 'yes I do',
      't2': 'my name is Ana',
    });
    expect(find.text('Meta do dia: 0/100 XP'), findsOneWidget);
  });

  testWidgets('"I has a reservation" não passa e a palavra fica oculta',
      (tester) async {
    await pumpLesson(tester, QueueStt(heard: ['I has a reservation']));
    await tapText(tester, 'Toque para falar');
    expect(find.text('Você disse: "I has a reservation"'), findsOneWidget);
    expect(find.text('___'), findsOneWidget);
    expect(find.text('have'), findsNothing);
    expect(find.text('Tentativa 1 de 3'), findsOneWidget);
    expect(find.text('Continuar'), findsNothing);
    expectNoAnswerVisible();
  });

  testWidgets('3 erros mostram o modelo e a aula segue', (tester) async {
    final (repo, tts) = await pumpLesson(
      tester,
      QueueStt(heard: ['banana', 'banana', 'banana']),
    );
    for (var i = 0; i < 2; i++) {
      await tapText(tester, 'Toque para falar');
      expect(find.textContaining('Ainda não'), findsOneWidget);
      expectNoAnswerVisible();
    }
    await tapText(tester, 'Toque para falar');
    expect(find.text('Uma forma de dizer:'), findsOneWidget);
    expect(find.text('I have a reservation'), findsOneWidget);
    await tester.tap(find.byTooltip('Ouvir a resposta'));
    expect(tts.spoken.last, 'I have a reservation');
    await tapText(tester, 'Continuar');
    expect(find.text('Diga o seu nome.'), findsOneWidget);
    expect(repo.completeCalls, isEmpty);

    // Curinga: "…" na tela e nunca "{*}" no áudio.
    await tapText(tester, 'Digitar resposta');
    for (var i = 0; i < 3; i++) {
      await typeAnswer(tester, 'banana');
    }
    expect(find.text('My name is …'), findsOneWidget);
    await tester.tap(find.byTooltip('Ouvir a resposta'));
    expect(tts.spoken.last, 'My name is');
  });

  testWidgets('sem microfone dá para concluir digitando', (tester) async {
    final (repo, _) = await pumpLesson(tester, QueueStt(isAvailable: false));
    expect(find.text(noMicMessage), findsOneWidget);
    expect(find.text('Toque para falar'), findsNothing);
    await typeAnswer(tester, 'I have a reservation');
    await tapText(tester, 'Continuar');
    await tester.enterText(find.byType(TextField), 'My name is Ana');
    await tester.tap(find.byTooltip('Enviar resposta'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Continuar');
    expect(repo.completeCalls.single['t2'], 'My name is Ana');
  });

  testWidgets('nada ouvido não gasta tentativa', (tester) async {
    await pumpLesson(tester, QueueStt(heard: [null]));
    await tapText(tester, 'Toque para falar');
    expect(find.text(nothingHeardMessage), findsOneWidget);
    expect(find.textContaining('Tentativa'), findsNothing);
    expect(find.textContaining('Você disse'), findsNothing);
  });

  testWidgets('dica e tradução só quando pedidas', (tester) async {
    await pumpLesson(tester, QueueStt());
    expect(find.textContaining('Yes, I...'), findsNothing);
    await tapText(tester, 'Dica');
    expect(find.text('Dica: Yes, I...'), findsOneWidget);
    await tapText(tester, 'Mostrar tradução');
    expect(find.text('Oi! Você tem reserva?'), findsOneWidget);
  });

  testWidgets('escutando: sem áudio; digitar cancela a escuta', (tester) async {
    final stt = QueueStt()..hold = true;
    final (_, tts) = await pumpLesson(tester, stt);
    await tester.tap(find.text('Toque para falar'));
    await tester.pump();
    expect(find.text('Ouvindo...'), findsOneWidget);
    final before = tts.spoken.length;
    await tester.tap(find.byTooltip('Ouvir de novo'));
    expect(tts.spoken.length, before);
    await tester.tap(find.text('Digitar resposta'));
    await tester.pumpAndSettle();
    expect(stt.cancels, 1);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text(nothingHeardMessage), findsNothing);
  });

  testWidgets('sair no meio da escuta cancela sem erro', (tester) async {
    final stt = QueueStt()..hold = true;
    await pumpLesson(tester, stt);
    await tester.tap(find.text('Toque para falar'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(stt.cancels, 1);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('fonte 2x em 360x640 sem overflow (${brightness.name})',
        (tester) async {
      await pumpLesson(
        tester,
        QueueStt(heard: ['I has a reservation', 'x', 'x']),
        size: const Size(360, 640),
        textScale: 2,
        brightness: brightness,
      );
      for (var i = 0; i < 3; i++) {
        await tapText(tester, 'Toque para falar');
        expect(tester.takeException(), isNull);
      }
      await tapText(tester, 'Continuar');
      await tapText(tester, 'Digitar resposta');
      // Teclado aberto: o campo continua inteiro dentro da área visível.
      tester.view.viewInsets = FakeViewPadding(
        bottom: 280 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(360),
      );
    });
  }
}
