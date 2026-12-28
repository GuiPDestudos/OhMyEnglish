import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/json_utils.dart';
import '../domain/track.dart';

typedef TrackDetail = ({
  TrackSummary track,
  List<TrackUnit> units,
  List<LessonCard> lessons,
});

class TracksRepository {
  TracksRepository(this._api);

  final ApiClient _api;

  Future<List<TrackSummary>> tracks() async {
    final res = await _api.get('/tracks');
    return objectList(res, 'tracks').map(TrackSummary.fromJson).toList();
  }

  Future<TrackDetail> track(String id) async {
    final res = await _api.get('/tracks/${Uri.encodeComponent(id)}');
    return (
      track: TrackSummary.fromJson(field<Map<String, dynamic>>(res, 'track')),
      units: objectList(res, 'units').map(TrackUnit.fromJson).toList(),
      lessons: objectList(res, 'lessons').map(LessonCard.fromJson).toList(),
    );
  }

  /// Manda o fuso do aparelho para o servidor devolver a sequência efetiva
  /// (0 se o aluno pulou um dia).
  Future<Progress> progress() async => Progress.fromJson(
        await _api.get(
          '/me/progress',
          query: {'tzOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes},
        ),
      );
}

final tracksRepositoryProvider = Provider<TracksRepository>(
  (ref) => TracksRepository(ref.watch(apiClientProvider)),
);

final tracksProvider = FutureProvider<List<TrackSummary>>(
  (ref) => ref.watch(tracksRepositoryProvider).tracks(),
);

final trackDetailProvider = FutureProvider.family<TrackDetail, String>(
  (ref, id) => ref.watch(tracksRepositoryProvider).track(id),
);

final progressProvider = FutureProvider<Progress>(
  (ref) => ref.watch(tracksRepositoryProvider).progress(),
);
