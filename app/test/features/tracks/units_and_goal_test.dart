import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/features/lesson/domain/lesson.dart';
import 'package:ohmyenglish/features/tracks/domain/track.dart';

import '../../helpers/fakes.dart';
import '../profile/profile_screen_test.dart' show pumpProfile;
import 'home_and_track_test.dart' show pumpApp;

/// 50 aulas em 5 unidades; as [done] primeiras concluídas.
List<LessonCard> fifty(int done) => [
      for (var i = 1; i <= 50; i++)
        LessonCard(
          id: 'tech-$i',
          title: 'Aula $i',
          order: i,
          level: 1,
          locked: i > done + 1,
          bestStars: i <= done ? 3 : 0,
          unit: (i - 1) ~/ 10 + 1,
          kind: i % 10 == 9 || i % 10 == 0
              ? LessonKind.conversation
              : LessonKind.standard,
        ),
    ];

const units = [
  TrackUnit(number: 1, title: 'Começando'),
  TrackUnit(number: 2, title: 'No escritório'),
  TrackUnit(number: 3, title: 'Reuniões'),
  TrackUnit(number: 4, title: 'Código'),
  TrackUnit(number: 5, title: 'Entrevistas'),
];

Progress progress({int dailyXp = 20, int reviewCount = 0}) => Progress(
      xp: 120,
      streak: 3,
      lessonsCompleted: 1,
      tracks: const [],
      dailyXp: dailyXp,
      dailyGoal: 100,
      reviewCount: reviewCount,
    );

void main() {
  testWidgets('trilha agrupa por unidades e marca conversação', (tester) async {
    await pumpApp(
      tester,
      tracks: FakeTracksRepository(units: units, lessons: fifty(0)),
      start: '/tracks/tech',
    );
    expect(find.text('Unidade 1 · Começando'), findsOneWidget);
    expect(find.text('0/10'), findsWidgets);
    expect(find.text('Aula 50'), findsNothing); // lista preguiçosa
    await tester.scrollUntilVisible(find.text('Aula 9'), 300);
    expect(find.textContaining('Conversação'), findsWidgets);
  });

  for (final done in [12, 37, 49]) {
    testWidgets('abre perto da próxima aula ($done concluídas)',
        (tester) async {
      await pumpApp(
        tester,
        tracks: FakeTracksRepository(units: units, lessons: fifty(done)),
        start: '/tracks/tech',
      );
      final next = find.text('Aula ${done + 1}');
      expect(next, findsOneWidget);
      expect(tester.getRect(next).bottom, lessThanOrEqualTo(1400));
      expect(find.text('Unidade 1 · Começando'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final start in ['/home', '/tracks/tech']) {
    testWidgets('fonte 2x em 360x640 sem overflow: $start', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(
        tester,
        tracks: FakeTracksRepository(
          units: units,
          lessons: start == '/home' ? null : fifty(37),
          progress: progress(dailyXp: 130, reviewCount: 4),
        ),
        start: start,
      );
      await tester.binding.setSurfaceSize(const Size(360, 640));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('fonte 2x em 360x640 sem overflow: Perfil', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpProfile(tester);
    await tester.binding.setSurfaceSize(const Size(360, 640));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('Licenças'), 300);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home mostra a meta e esconde a revisão sem itens',
      (tester) async {
    await pumpApp(tester, tracks: FakeTracksRepository(progress: progress()));
    expect(find.text('20 de 100 XP'), findsOneWidget);
    expect(find.textContaining('Meta batida'), findsNothing);
    expect(find.textContaining('Revisar palavras'), findsNothing);
  });

  testWidgets('meta batida e cartão de revisão', (tester) async {
    await pumpApp(
      tester,
      tracks: FakeTracksRepository(
        progress: progress(dailyXp: 130, reviewCount: 4),
      ),
    );
    expect(find.textContaining('Meta batida'), findsOneWidget);
    expect(find.text('Revisar palavras (4)'), findsOneWidget);
  });

  testWidgets('Perfil troca a meta diária e recarrega o progresso',
      (tester) async {
    final (auth, repo) = await pumpProfile(tester);
    final before = repo.progressCalls;
    await tester.tap(find.text('Intenso · 200 XP'));
    await tester.pumpAndSettle();
    expect(auth.dailyGoals, [200]);
    expect(repo.progressCalls, before + 1);
    expect(find.text('Meta diária alterada.'), findsOneWidget);
    expect(find.text('Licenças'), findsOneWidget);
  });

  testWidgets('Perfil mostra o erro ao trocar a meta', (tester) async {
    final (auth, _) = await pumpProfile(tester);
    auth.dailyGoalError = Exception('falhou');
    await tester.tap(find.text('Leve · 50 XP'));
    await tester.pumpAndSettle();
    expect(auth.dailyGoals, isEmpty);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Meta diária alterada.'), findsNothing);
  });
}
