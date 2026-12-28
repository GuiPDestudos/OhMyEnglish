import '../../../core/network/json_utils.dart';

/// Palavra vencida para revisar. A resposta certa é [term].
class ReviewItem {
  const ReviewItem({
    required this.lessonId,
    required this.vocabId,
    required this.term,
    required this.meaningPt,
    required this.emoji,
    required this.imageQuery,
    required this.example,
    required this.options,
  });

  final String lessonId;
  final String vocabId;
  final String term;
  final String meaningPt;
  final String emoji;
  final String imageQuery;
  final String example;
  final List<String> options;

  factory ReviewItem.fromJson(Map<String, dynamic> json) => ReviewItem(
        lessonId: field<String>(json, 'lessonId'),
        vocabId: field<String>(json, 'vocabId'),
        term: field<String>(json, 'term'),
        meaningPt: field<String>(json, 'meaningPt'),
        emoji: field<String>(json, 'emoji'),
        imageQuery: field<String>(json, 'imageQuery'),
        example: field<String>(json, 'example'),
        options: field<List<dynamic>>(json, 'options').cast<String>().toList(),
      );
}

typedef ReviewAnswer = ({String lessonId, String vocabId, String answer});

class ReviewResult {
  const ReviewResult({
    required this.correct,
    required this.total,
    required this.xpEarned,
    required this.totalXp,
    required this.streak,
    required this.dailyXp,
    required this.dailyGoal,
    required this.remaining,
  });

  final int correct;
  final int total;
  final int xpEarned;
  final int totalXp;
  final int streak;
  final int dailyXp;
  final int dailyGoal;

  /// Palavras que ainda estão vencidas.
  final int remaining;

  factory ReviewResult.fromJson(Map<String, dynamic> json) => ReviewResult(
        correct: field<num>(json, 'correct').toInt(),
        total: field<num>(json, 'total').toInt(),
        xpEarned: field<num>(json, 'xpEarned').toInt(),
        totalXp: field<num>(json, 'totalXp').toInt(),
        streak: field<num>(json, 'streak').toInt(),
        dailyXp: field<num>(json, 'dailyXp').toInt(),
        dailyGoal: field<num>(json, 'dailyGoal').toInt(),
        remaining: field<num>(json, 'remaining').toInt(),
      );
}
