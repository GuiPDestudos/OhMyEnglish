import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/theme/app_theme.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/onboarding/presentation/onboarding_screen.dart';
import 'package:ohmyenglish/features/tracks/data/tracks_repository.dart';
import 'package:ohmyenglish/features/tracks/domain/track.dart';

import '../../helpers/fakes.dart';

List<TrackSummary> fiveTracks() => [
      for (final (id, title, emoji) in [
        ('basics', 'Básico do dia a dia', '💬'),
        ('tech', 'Engenharia da Computação', '💻'),
        ('work', 'Trabalho', '💼'),
        ('study', 'Estudos', '🎓'),
        ('travel', 'Viagens', '✈️'),
      ])
        TrackSummary(
          id: id,
          title: title,
          emoji: emoji,
          description: 'desc $id',
          color: const Color(0xFF5B4BDB),
          lessonCount: 2,
        ),
    ];

Future<void> pumpOnboarding(
  WidgetTester tester,
  FakeAuthRepository repo,
  Future<List<TrackSummary>> Function() tracks,
) async {
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, _) => const OnboardingScreen()),
    GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
  ]);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        tracksProvider.overrideWith((ref) => tracks()),
      ],
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('mostra 5 trilhas; "Começar" só habilita após escolher',
      (tester) async {
    final repo = FakeAuthRepository();
    await pumpOnboarding(tester, repo, () async => fiveTracks());
    expect(find.text('Trabalho'), findsOneWidget);
    expect(find.text('Viagens'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

    await tester.tap(find.text('Estudos'));
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);

    await tester.tap(find.text('Começar'));
    await tester.pumpAndSettle();
    expect(repo.selectedTrack, 'study');
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('seleção é única', (tester) async {
    await pumpOnboarding(tester, FakeAuthRepository(), () async => fiveTracks());
    await tester.tap(find.text('Estudos'));
    await tester.pump();
    await tester.ensureVisible(find.text('Viagens'));
    await tester.pump();
    await tester.tap(find.text('Viagens'));
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });

  testWidgets('erro ao listar trilhas mostra "Tentar de novo" e recarrega',
      (tester) async {
    var calls = 0;
    await pumpOnboarding(tester, FakeAuthRepository(), () async {
      calls++;
      if (calls == 1) throw const NetworkException();
      return fiveTracks();
    });
    expect(find.text('Tentar de novo'), findsOneWidget);
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(find.text('Trabalho'), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('lista vazia mostra estado vazio', (tester) async {
    await pumpOnboarding(tester, FakeAuthRepository(), () async => []);
    expect(find.textContaining('Nenhuma trilha'), findsOneWidget);
  });
}
