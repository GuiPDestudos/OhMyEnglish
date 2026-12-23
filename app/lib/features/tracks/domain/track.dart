import 'package:flutter/material.dart';

import '../../../core/network/json_utils.dart';

Color parseHexColor(String hex) {
  final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex);
  if (m == null) return const Color(0xFF5B4BDB);
  return Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
}

class TrackSummary {
  const TrackSummary({
    required this.id,
    required this.title,
    required this.emoji,
    required this.description,
    required this.color,
    required this.lessonCount,
  });

  final String id;
  final String title;
  final String emoji;
  final String description;
  final Color color;
  final int lessonCount;

  factory TrackSummary.fromJson(Map<String, dynamic> json) => TrackSummary(
        id: field<String>(json, 'id'),
        title: field<String>(json, 'title'),
        emoji: field<String>(json, 'emoji'),
        description: field<String>(json, 'description'),
        color: parseHexColor(field<String>(json, 'color')),
        lessonCount: field<num>(json, 'lessonCount').toInt(),
      );
}

class LessonCard {
  const LessonCard({
    required this.id,
    required this.title,
    required this.order,
    required this.level,
    required this.locked,
    required this.bestStars,
  });

  final String id;
  final String title;
  final int order;
  final int level;
  final bool locked;
  final int bestStars;

  bool get completed => bestStars >= 1;

  factory LessonCard.fromJson(Map<String, dynamic> json) => LessonCard(
        id: field<String>(json, 'id'),
        title: field<String>(json, 'title'),
        order: field<num>(json, 'order').toInt(),
        level: field<num>(json, 'level').toInt(),
        locked: field<bool>(json, 'locked'),
        bestStars: field<num>(json, 'bestStars').toInt(),
      );
}

class TrackProgress {
  const TrackProgress({
    required this.trackId,
    required this.completed,
    required this.total,
  });

  final String trackId;
  final int completed;
  final int total;

  double get fraction => total == 0 ? 0 : (completed / total).clamp(0, 1);

  factory TrackProgress.fromJson(Map<String, dynamic> json) => TrackProgress(
        trackId: field<String>(json, 'trackId'),
        completed: field<num>(json, 'completed').toInt(),
        total: field<num>(json, 'total').toInt(),
      );
}

class Progress {
  const Progress({
    required this.xp,
    required this.streak,
    required this.lessonsCompleted,
    required this.tracks,
  });

  final int xp;
  final int streak;
  final int lessonsCompleted;
  final List<TrackProgress> tracks;

  factory Progress.fromJson(Map<String, dynamic> json) => Progress(
        xp: field<num>(json, 'xp').toInt(),
        streak: field<num>(json, 'streak').toInt(),
        lessonsCompleted: field<num>(json, 'lessonsCompleted').toInt(),
        tracks: objectList(json, 'tracks').map(TrackProgress.fromJson).toList(),
      );
}

/// Próxima lição a continuar: a primeira liberada e ainda não concluída.
/// Se todas estiverem concluídas, devolve a primeira (para revisar).
LessonCard? nextLesson(List<LessonCard> lessons) {
  final sorted = [...lessons]..sort((a, b) => a.order.compareTo(b.order));
  for (final l in sorted) {
    if (!l.locked && !l.completed) return l;
  }
  for (final l in sorted) {
    if (!l.locked) return l;
  }
  return null;
}
