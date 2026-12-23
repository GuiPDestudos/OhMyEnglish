import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Resultado de busca de imagem (`WebImage` do contrato da API).
class ImageHit {
  const ImageHit({
    required this.url,
    required this.thumbUrl,
    required this.title,
    required this.author,
    required this.license,
  });

  final String url;
  final String thumbUrl;
  final String title;
  final String author;
  final String license;

  static ImageHit? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final url = raw['url'];
    final thumb = raw['thumbUrl'];
    if (url is! String || thumb is! String || thumb.isEmpty) return null;
    return ImageHit(
      url: url,
      thumbUrl: thumb,
      title: raw['title']?.toString() ?? '',
      author: raw['author']?.toString() ?? '',
      license: raw['license']?.toString() ?? '',
    );
  }
}

class ImageRepository {
  ImageRepository(this._api);

  final ApiClient _api;

  /// Nunca lança: qualquer falha vira lista vazia (o app usa o emoji).
  Future<List<ImageHit>> search(String q) async {
    final query = q.trim();
    if (query.isEmpty || query.length > 80) return const [];
    try {
      final res = await _api.get('/images', query: {'q': query});
      final list = res['images'];
      if (list is! List) return const [];
      return [
        for (final item in list) ?ImageHit.tryParse(item),
      ];
    } catch (_) {
      return const [];
    }
  }
}

final imageRepositoryProvider = Provider<ImageRepository>(
  (ref) => ImageRepository(ref.watch(apiClientProvider)),
);

/// Busca por consulta, mantida viva durante a sessão (cache em memória).
final imageSearchProvider =
    FutureProvider.family<List<ImageHit>, String>((ref, query) {
  return ref
      .watch(imageRepositoryProvider)
      .search(query.trim().toLowerCase());
});
