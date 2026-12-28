import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/theme/app_theme.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/images/data/image_repository.dart';
import 'package:ohmyenglish/features/review/data/review_repository.dart';
import 'package:ohmyenglish/features/review/domain/review.dart';
import 'package:ohmyenglish/features/review/presentation/review_screen.dart';
import 'package:ohmyenglish/features/tracks/data/tracks_repository.dart';

import '../../helpers/fakes.dart';

ReviewItem item(String id, String term) => ReviewItem.fromJson({
      'lessonId': 'basics-01',
      'vocabId': id,
      'term': term,
      'meaningPt': 'significado de $term',
      'emoji': '👋',
      'imageQuery': 'wave',
      'example': 'Say $term.',
      'options': ['hey', 'see ya', 'take care', 'not much'],
    });

class FakeReviewRepository implements ReviewRepository {
  FakeReviewRepository(this.list);
  List<ReviewItem> list;
  int failures = 0;
  final submitted = <List<ReviewAnswer>>[];

  @override
  Future<List<ReviewItem>> items() async => list;

  @override
  Future<ReviewResult> submit(
    List<ReviewAnswer> answers,
    int tzOffsetMinutes,
  ) async {
    submitted.add(answers);
    if (failures > 0) {
      failures--;
      throw const NetworkException();
    }
    return const ReviewResult(
      correct: 1,
      total: 2,
      xpEarned: 3,
      totalXp: 123,
      streak: 3,
      dailyXp: 3,
      dailyGoal: 100,
      remaining: 0,
    );
  }
}

Future<(FakeTracksRepository, FakeAuthRepository)> pumpReview(
  WidgetTester tester,
  FakeReviewRepository repo, {
  Size size = const Size(420, 1000),
  double textScale = 1,
}) async {
  final tracks = FakeTracksRepository();
  final auth = FakeAuthRepository(hasTokenValue: true);
  final router = GoRouter(
    initialLocation: '/review',
    routes: [
      GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
      GoRoute(path: '/review', builder: (_, _) => const ReviewScreen()),
    ],
  );
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        reviewRepositoryProvider.overrideWithValue(repo),
        tracksRepositoryProvider.overrideWithValue(tracks),
        authRepositoryProvider.overrideWithValue(auth),
        imageSearchProvider.overrideWith((ref, q) async => <ImageHit>[]),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: Consumer(
            builder: (context, ref, _) {
              ref.watch(progressProvider);
              return child!;
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (tracks, auth);
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('responde todas, envia uma vez e mostra o resultado',
      (tester) async {
    final repo = FakeReviewRepository([item('v1', 'hey'), item('v5', 'see ya')]);
    final (tracks, auth) = await pumpReview(tester, repo);
    final progressBefore = tracks.progressCalls;
    final meBefore = auth.meCalls;
    await tapText(tester, 'hey');
    expect(find.textContaining('Isso aí!'), findsOneWidget);
    await tapText(tester, 'Continuar');
    await tapText(tester, 'hey');
    expect(find.textContaining('A resposta certa é "see ya"'), findsOneWidget);
    expect(repo.submitted, isEmpty);
    await tapText(tester, 'Continuar');
    expect(repo.submitted.single, [
      (lessonId: 'basics-01', vocabId: 'v1', answer: 'hey'),
      (lessonId: 'basics-01', vocabId: 'v5', answer: 'hey'),
    ]);
    expect(find.text('Você acertou 1 de 2'), findsOneWidget);
    expect(find.text('+3 XP'), findsOneWidget);
    expect(tracks.progressCalls, progressBefore + 1);
    expect(auth.meCalls, greaterThan(meBefore));
    await tapText(tester, 'Voltar');
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('erro no envio permite reenviar as mesmas respostas',
      (tester) async {
    final repo = FakeReviewRepository([item('v1', 'hey')])..failures = 1;
    await pumpReview(tester, repo);
    await tapText(tester, 'hey');
    await tapText(tester, 'Continuar');
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    await tapText(tester, 'Tentar de novo');
    expect(repo.submitted, hasLength(2));
    expect(repo.submitted[1], repo.submitted[0]);
    expect(find.text('Você acertou 1 de 2'), findsOneWidget);
  });

  testWidgets('sem itens: "Nada para revisar"', (tester) async {
    await pumpReview(tester, FakeReviewRepository([]));
    expect(find.text(emptyReviewMessage), findsOneWidget);
  });

  testWidgets('fonte 2x em 360x640 sem overflow', (tester) async {
    final repo = FakeReviewRepository([item('v1', 'hey')]);
    await pumpReview(tester, repo, size: const Size(360, 640), textScale: 2);
    await tapText(tester, 'hey');
    expect(tester.takeException(), isNull);
    await tapText(tester, 'Continuar');
    expect(tester.takeException(), isNull);
  });
}
