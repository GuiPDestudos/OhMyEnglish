import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/theme/app_theme.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/images/data/image_repository.dart';
import 'package:ohmyenglish/features/tracks/data/tracks_repository.dart';
import 'package:ohmyenglish/features/tracks/presentation/home_screen.dart';
import 'package:ohmyenglish/features/tracks/presentation/track_screen.dart';

import '../../helpers/fakes.dart';

Future<GoRouter> pumpApp(
  WidgetTester tester, {
  required FakeTracksRepository tracks,
  String start = '/home',
  Brightness brightness = Brightness.light,
}) async {
  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
      GoRoute(path: '/profile', builder: (_, _) => const Text('PROFILE')),
      GoRoute(
        path: '/tracks/:trackId',
        builder: (_, s) => TrackScreen(trackId: s.pathParameters['trackId']!),
      ),
      GoRoute(
        path: '/lessons/:lessonId',
        builder: (_, s) => Text('LESSON ${s.pathParameters['lessonId']}'),
      ),
    ],
  );
  await tester.binding.setSurfaceSize(const Size(420, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(hasTokenValue: true),
        ),
        tracksRepositoryProvider.overrideWithValue(tracks),
        imageSearchProvider.overrideWith((ref, q) async => <ImageHit>[]),
      ],
      child: MaterialApp.router(
        theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('Home mostra saudação, sequência, XP e as 5 trilhas',
      (tester) async {
    await pumpApp(tester, tracks: FakeTracksRepository());
    expect(find.textContaining('Ana'), findsWidgets);
    expect(find.text('3'), findsOneWidget); // sequência
    expect(find.text('120'), findsOneWidget); // XP
    // trilha em destaque (tech) + 4 no grid = 5 títulos
    for (final t in [
      'Básico do dia a dia',
      'Engenharia da Computação',
      'Trabalho',
      'Estudos',
      'Viagens',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.text('Continuar'), findsOneWidget);
  });

  testWidgets('Continuar abre a próxima lição desbloqueada', (tester) async {
    await pumpApp(tester, tracks: FakeTracksRepository());
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('LESSON tech-01'), findsOneWidget);
  });

  testWidgets('Continuar pula lições já concluídas', (tester) async {
    await pumpApp(tester, tracks: FakeTracksRepository(firstStars: 2));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('LESSON tech-02'), findsOneWidget);
  });

  testWidgets('tocar numa trilha abre a tela da trilha', (tester) async {
    await pumpApp(tester, tracks: FakeTracksRepository());
    await tester.tap(find.text('Viagens'));
    await tester.pumpAndSettle();
    expect(find.text('Primeira aula'), findsOneWidget);
  });

  testWidgets('ícone de perfil leva ao perfil', (tester) async {
    await pumpApp(tester, tracks: FakeTracksRepository());
    await tester.tap(find.byTooltip('Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('PROFILE'), findsOneWidget);
  });

  testWidgets('erro ao carregar trilhas: "Tentar de novo" recarrega',
      (tester) async {
    final repo = FakeTracksRepository()..tracksError = const NetworkException();
    await pumpApp(tester, tracks: repo);
    expect(find.text('Tentar de novo'), findsOneWidget);
    repo.tracksError = null;
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(find.text('Viagens'), findsOneWidget);
    expect(repo.tracksCalls, 2);
  });

  testWidgets('Home funciona no tema escuro', (tester) async {
    await pumpApp(
      tester,
      tracks: FakeTracksRepository(),
      brightness: Brightness.dark,
    );
    expect(find.text('Continuar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('puxar para atualizar recarrega as trilhas', (tester) async {
    final repo = FakeTracksRepository();
    await pumpApp(tester, tracks: repo);
    await tester.fling(find.byType(Scrollable).first, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(repo.tracksCalls, 2);
  });

  group('TrackScreen', () {
    testWidgets('lista lições; bloqueada mostra aviso e não navega',
        (tester) async {
      await pumpApp(
        tester,
        tracks: FakeTracksRepository(),
        start: '/tracks/tech',
      );
      expect(find.text('Primeira aula'), findsOneWidget);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
      await tester.tap(find.text('Segunda aula'));
      await tester.pumpAndSettle();
      expect(
        find.text('Conclua a lição anterior com pelo menos 1 estrela'),
        findsOneWidget,
      );
      expect(find.textContaining('LESSON'), findsNothing);
    });

    testWidgets('lição liberada navega', (tester) async {
      await pumpApp(
        tester,
        tracks: FakeTracksRepository(),
        start: '/tracks/tech',
      );
      await tester.tap(find.text('Primeira aula'));
      await tester.pumpAndSettle();
      expect(find.text('LESSON tech-01'), findsOneWidget);
    });

    testWidgets('mostra estrelas conquistadas no semantics', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(
        tester,
        tracks: FakeTracksRepository(firstStars: 2),
        start: '/tracks/tech',
      );
      expect(find.byIcon(Icons.star_rounded), findsNWidgets(2));
      expect(find.byIcon(Icons.lock_rounded), findsNothing);
      handle.dispose();
    });
  });
}
