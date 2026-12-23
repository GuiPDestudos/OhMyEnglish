import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../data/image_repository.dart';

/// Gerenciador de cache usado pelo [WebImage]. `null` = padrão do pacote
/// (cache temporário no aparelho). Substituído nos testes.
final webImageCacheManagerProvider = Provider<BaseCacheManager?>((ref) => null);

/// Imagem da web para um termo. Nunca quebra a aula: sem resultado ou com
/// erro de carregamento, mostra o emoji grande sobre fundo tonal.
class WebImage extends ConsumerWidget {
  const WebImage({
    super.key,
    required this.query,
    required this.emoji,
    required this.label,
    this.size = 160,
  });

  final String query;
  final String emoji;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final search = ref.watch(imageSearchProvider(query));
    return Semantics(
      label: label,
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.radius),
          child: search.when(
            loading: () => _Placeholder(size: size),
            error: (_, _) => _EmojiFallback(emoji: emoji, size: size),
            data: (hits) {
              if (hits.isEmpty) return _EmojiFallback(emoji: emoji, size: size);
              final hit = hits.first;
              return CachedNetworkImage(
                imageUrl: hit.thumbUrl,
                cacheManager: ref.watch(webImageCacheManagerProvider),
                width: size,
                height: size,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (_, _) => _Placeholder(size: size),
                errorWidget: (_, _, _) => _EmojiFallback(emoji: emoji, size: size),
                imageBuilder: (_, provider) => Stack(
                  fit: StackFit.expand,
                  children: [
                    Image(image: provider, fit: BoxFit.cover),
                    if (size >= 120) _Credit(hit: hit),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: const Key('web-image-placeholder'),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: SizedBox(
          width: size * 0.2,
          height: size * 0.2,
          child: const CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _EmojiFallback extends StatelessWidget {
  const _EmojiFallback({required this.emoji, required this.size});
  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Center(
        child: Text(emoji, style: TextStyle(fontSize: size * 0.5)),
      ),
    );
  }
}

class _Credit extends StatelessWidget {
  const _Credit({required this.hit});
  final ImageHit hit;

  @override
  Widget build(BuildContext context) {
    final parts = [
      if (hit.author.isNotEmpty) hit.author,
      if (hit.license.isNotEmpty) hit.license,
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        width: double.infinity,
        color: Colors.black54,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          parts.join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 10),
        ),
      ),
    );
  }
}
