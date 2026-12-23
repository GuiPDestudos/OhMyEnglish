import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/json_utils.dart';
import '../domain/lesson.dart';

class LessonRepository {
  LessonRepository(this._api);

  final ApiClient _api;

  Future<Lesson> lesson(String id) async {
    final res = await _api.get('/lessons/${Uri.encodeComponent(id)}');
    return Lesson.fromJson(field<Map<String, dynamic>>(res, 'lesson'));
  }

  Future<LessonResult> complete(
    String id,
    Map<String, String> answers,
    int tzOffsetMinutes,
  ) async {
    final res = await _api.post(
      '/lessons/${Uri.encodeComponent(id)}/complete',
      {'answers': answers, 'tzOffsetMinutes': tzOffsetMinutes},
    );
    return LessonResult.fromJson(field<Map<String, dynamic>>(res, 'result'));
  }
}

final lessonRepositoryProvider = Provider<LessonRepository>(
  (ref) => LessonRepository(ref.watch(apiClientProvider)),
);
