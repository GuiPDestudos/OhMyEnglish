import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/core/network/api_client.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/tracks/data/tracks_repository.dart';

import '../helpers/fakes.dart';

class _RecordingApi implements ApiClient {
  final calls = <(String, Map<String, dynamic>?)>[];

  @override
  Future<Map<String, dynamic>> get(String path,
      {Map<String, dynamic>? query}) async {
    calls.add((path, query));
    if (path == '/me') {
      return {
        'user': {
          'id': 1, 'name': 'A', 'email': 'a@b.co', 'xp': 0, 'streak': 0,
          'dailyGoal': 100,
          'selectedTrackId': null,
        },
      };
    }
    return {
      'xp': 0, 'streak': 0, 'lessonsCompleted': 0, 'tracks': <Object>[],
      'dailyXp': 0, 'dailyGoal': 100, 'reviewCount': 0,
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final offset = DateTime.now().timeZoneOffset.inMinutes;

  test('GET /me envia tzOffsetMinutes do aparelho', () async {
    final api = _RecordingApi();
    await AuthRepository(api, MemoryTokenStorage()).me();
    expect(api.calls.single.$1, '/me');
    expect(api.calls.single.$2, {'tzOffsetMinutes': offset});
  });

  test('GET /me/progress envia tzOffsetMinutes do aparelho', () async {
    final api = _RecordingApi();
    await TracksRepository(api).progress();
    expect(api.calls.single.$1, '/me/progress');
    expect(api.calls.single.$2, {'tzOffsetMinutes': offset});
  });
}
