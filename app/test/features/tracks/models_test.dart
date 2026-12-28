import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/features/auth/domain/user.dart';
import 'package:ohmyenglish/features/tracks/domain/track.dart';

void main() {
  test('User.fromJson aceita selectedTrackId nulo e lança em campo ausente', () {
    final u = User.fromJson({
      'id': 1, 'name': 'Ana Maria', 'email': 'a@b.co', 'xp': 0, 'streak': 0,
      'selectedTrackId': null, 'dailyGoal': 100,
    });
    expect(u.selectedTrackId, isNull);
    expect(u.firstName, 'Ana');
    expect(
      () => User.fromJson({'id': 1}),
      throwsA(isA<FormatException>().having((e) => e.message, 'msg', contains('name'))),
    );
  });

  test('TrackSummary.fromJson converte a cor', () {
    final t = TrackSummary.fromJson({
      'id': 'tech', 'title': 'T', 'emoji': '💻', 'description': 'd',
      'color': '#0EA5E9', 'lessonCount': 2,
    });
    expect(t.color, const Color(0xFF0EA5E9));
  });

  test('LessonCard e nextLesson', () {
    LessonCard l(int o, bool locked, int stars) => LessonCard(
          id: 'x-$o', title: 't', order: o, level: 1, locked: locked, bestStars: stars,
        );
    expect(nextLesson([l(1, false, 3), l(2, false, 0), l(3, true, 0)])?.order, 2);
    expect(nextLesson([l(2, false, 0), l(1, false, 1)])?.order, 2);
    expect(nextLesson([l(1, false, 3), l(2, false, 1)])?.order, 1); // revisar
    expect(nextLesson([l(1, true, 0)]), isNull);
    expect(nextLesson([]), isNull);
  });

  test('Progress.fromJson', () {
    final p = Progress.fromJson({
      'xp': 65, 'streak': 1, 'lessonsCompleted': 1,
      'dailyXp': 65, 'dailyGoal': 100, 'reviewCount': 2,
      'tracks': [
        {'trackId': 'basics', 'completed': 1, 'total': 2},
      ],
    });
    expect(p.tracks.single.fraction, 0.5);
    expect(
      () => Progress.fromJson({'xp': 1, 'streak': 1, 'lessonsCompleted': 1}),
      throwsFormatException,
    );
  });
}
