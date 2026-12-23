import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/theme/app_theme.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/profile/presentation/profile_screen.dart';
import 'package:ohmyenglish/features/tracks/data/tracks_repository.dart';
import 'package:ohmyenglish/features/tracks/domain/track.dart';

import '../../helpers/fakes.dart';

const _progress = Progress(
  xp: 65,
  streak: 2,
  lessonsCompleted: 3,
  tracks: [
    TrackProgress(trackId: 'basics', completed: 1, total: 2),
    TrackProgress(trackId: 'tech', completed: 2, total: 2),
    TrackProgress(trackId: 'work', completed: 0, total: 2),
    TrackProgress(trackId: 'study', completed: 0, total: 2),
    TrackProgress(trackId: 'travel', completed: 0, total: 2),
  ],
);

class _FailingProgressRepo extends FakeTracksRepository {
  _FailingProgressRepo() : super(progress: _progress);
  bool fail = true;

  @override
  Future<Progress> progress() async {
    if (fail) throw const NetworkException();
    return super.progress();
  }
}

Future<(FakeAuthRepository, FakeTracksRepository)> pumpProfile(
  WidgetTester tester, {
  FakeTracksRepository? tracks,
}) async {
  final auth = FakeAuthRepository(hasTokenValue: true);
  final repo = tracks ?? FakeTracksRepository(progress: _progress);
  final router = GoRouter(
    initialLocation: '/profile',
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const Text('LOGIN')),
      GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
      GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
    ],
  );
  await tester.binding.setSurfaceSize(const Size(420, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        tracksRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return (auth, repo);
}

void main() {
  testWidgets('mostra nome, e-mail, XP, sequência, lições e 5 barras',
      (tester) async {
    await pumpProfile(tester);
    expect(find.text('Ana Souza'), findsOneWidget);
    expect(find.text('ana@x.com'), findsOneWidget);
    expect(find.text('65'), findsOneWidget); // XP do progresso (não do user)
    expect(find.text('2'), findsOneWidget); // sequência
    expect(find.text('3'), findsOneWidget); // lições concluídas
    expect(find.byType(LinearProgressIndicator), findsNWidgets(5));
    expect(find.text('Engenharia da Computação'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
  });

  testWidgets('"Sair" faz logout e vai para /login', (tester) async {
    final (auth, _) = await pumpProfile(tester);
    await tester.ensureVisible(find.text('Sair'));
    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();
    expect(auth.logoutCalls, 1);
    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets('trocar trilha principal salva a escolha', (tester) async {
    final (auth, _) = await pumpProfile(tester);
    await tester.ensureVisible(find.text('Trocar trilha principal'));
    await tester.tap(find.text('Trocar trilha principal'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('Viagens'),
    ));
    await tester.pumpAndSettle();
    expect(auth.selectedTrack, 'travel');
    expect(find.text('Trilha principal alterada.'), findsOneWidget);
  });

  testWidgets('erro no progresso mostra "Tentar de novo" e recarrega',
      (tester) async {
    final repo = _FailingProgressRepo();
    await pumpProfile(tester, tracks: repo);
    expect(find.text('Tentar de novo'), findsOneWidget);
    repo.fail = false;
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNWidgets(5));
  });
}
