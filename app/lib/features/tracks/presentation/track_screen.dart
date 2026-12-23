import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/async_view.dart';
import '../data/tracks_repository.dart';
import '../domain/track.dart';

const lockedLessonMessage = 'Conclua a lição anterior com pelo menos 1 estrela';

class TrackScreen extends ConsumerWidget {
  const TrackScreen({super.key, required this.trackId});

  final String trackId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(trackDetailProvider(trackId));
    final track = detail.value?.track;
    return Scaffold(
      appBar: AppBar(
        title: Text(track == null ? 'Trilha' : '${track.emoji}  ${track.title}'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(trackDetailProvider(trackId));
            await ref
                .read(trackDetailProvider(trackId).future)
                .then((_) {}, onError: (_) {});
          },
          child: AsyncView<TrackDetail>(
            value: detail,
            onRetry: () => ref.invalidate(trackDetailProvider(trackId)),
            isEmpty: (d) => d.lessons.isEmpty,
            emptyText: 'Esta trilha ainda não tem aulas.',
            data: (d) => ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(Gaps.m),
              itemCount: d.lessons.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: Gaps.s),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: Gaps.s),
                    child: Text(d.track.description),
                  );
                }
                return _LessonTile(lesson: d.lessons[i - 1], color: d.track.color);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LessonTile extends StatelessWidget {
  const _LessonTile({required this.lesson, required this.color});

  final LessonCard lesson;
  final Color color;

  void _open(BuildContext context) {
    if (lesson.locked) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(lockedLessonMessage)));
      return;
    }
    context.push(Routes.lesson(lesson.id));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = lesson.locked
        ? 'bloqueada'
        : lesson.bestStars == 0
            ? 'não concluída'
            : '${lesson.bestStars} de 3 estrelas';
    return Semantics(
      button: true,
      enabled: !lesson.locked,
      label: 'Lição ${lesson.order}: ${lesson.title}, nível ${lesson.level}, $status',
      excludeSemantics: true,
      onTap: () => _open(context),
      child: Card(
        child: InkWell(
          onTap: () => _open(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Opacity(
              opacity: lesson.locked ? 0.6 : 1,
              child: Padding(
                padding: const EdgeInsets.all(Gaps.m),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.2),
                      foregroundColor: color,
                      child: Text(
                        '${lesson.order}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: Gaps.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lesson.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Nível ${lesson.level}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (lesson.locked)
                      const Icon(Icons.lock_rounded)
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var s = 1; s <= 3; s++)
                            Icon(
                              s <= lesson.bestStars
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              color: s <= lesson.bestStars
                                  ? const Color(0xFFFFB400)
                                  : theme.colorScheme.outline,
                              size: 24,
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
