import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/json_utils.dart';
import '../domain/review.dart';

class ReviewRepository {
  ReviewRepository(this._api);

  final ApiClient _api;

  Future<List<ReviewItem>> items() async {
    final res = await _api.get('/me/review');
    return objectList(res, 'items').map(ReviewItem.fromJson).toList();
  }

  Future<ReviewResult> submit(
    List<ReviewAnswer> answers,
    int tzOffsetMinutes,
  ) async {
    final res = await _api.post('/me/review', {
      'answers': [
        for (final a in answers)
          {'lessonId': a.lessonId, 'vocabId': a.vocabId, 'answer': a.answer},
      ],
      'tzOffsetMinutes': tzOffsetMinutes,
    });
    return ReviewResult.fromJson(field<Map<String, dynamic>>(res, 'result'));
  }
}

final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => ReviewRepository(ref.watch(apiClientProvider)),
);
