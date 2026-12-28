import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/tracks_repository.dart';
import '../domain/track.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref, String? selectedId) async {
    ref.invalidate(tracksProvider);
    ref.invalidate(progressProvider);
    if (selectedId != null) ref.invalidate(trackDetailProvider(selectedId));
    await Future.wait([
      ref.read(tracksProvider.future).then((_) {}, onError: (_) {}),
      ref.read(progressProvider.future).then((_) {}, onError: (_) {}),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final tracks = ref.watch(tracksProvider);
    final progress = ref.watch(progressProvider).value;
    final selectedId = user?.selectedTrackId;
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _refresh(ref, selectedId),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(Gaps.m),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      user == null ? 'Oi! 👋' : 'Oi, ${user.firstName}! 👋',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Perfil',
                    iconSize: 28,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.account_circle_rounded),
                    onPressed: () => context.push(Routes.profile),
                  ),
                ],
              ),
              const SizedBox(height: Gaps.s),
              Wrap(
                spacing: Gaps.s,
                runSpacing: Gaps.s,
                children: [
                  _StatChip(
                    emoji: '🔥',
                    value: '${progress?.streak ?? user?.streak ?? 0}',
                    unit: 'dias',
                    semantics: 'Sequência de dias',
                  ),
                  _StatChip(
                    emoji: '⭐',
                    value: '${progress?.xp ?? user?.xp ?? 0}',
                    unit: 'XP',
                    semantics: 'Pontos de experiência',
                  ),
                ],
              ),
              if (progress != null) ...[
                const SizedBox(height: Gaps.m),
                _DailyGoalCard(
                  dailyXp: progress.dailyXp,
                  dailyGoal: progress.dailyGoal,
                ),
                if (progress.reviewCount > 0) ...[
                  const SizedBox(height: Gaps.s),
                  _ReviewCard(count: progress.reviewCount),
                ],
              ],
              const SizedBox(height: Gaps.l),
              AsyncView<List<TrackSummary>>(
                value: tracks,
                onRetry: () => ref.invalidate(tracksProvider),
                isEmpty: (l) => l.isEmpty,
                emptyText: 'Nenhuma trilha disponível no momento.',
                data: (list) => _TracksContent(
                  tracks: list,
                  selectedId: selectedId,
                  progress: progress,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TracksContent extends ConsumerWidget {
  const _TracksContent({
    required this.tracks,
    required this.selectedId,
    required this.progress,
  });

  final List<TrackSummary> tracks;
  final String? selectedId;
  final Progress? progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = tracks.where((t) => t.id == selectedId).firstOrNull;
    final others = tracks.where((t) => t.id != selected?.id).toList();
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selected != null) ...[
          Text(
            'Sua trilha',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Gaps.s),
          _FeaturedTrack(track: selected),
          const SizedBox(height: Gaps.l),
        ],
        Text(
          selected == null ? 'Trilhas' : 'Outras trilhas',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: Gaps.s),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: others.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: Gaps.s,
            crossAxisSpacing: Gaps.s,
            // A parte de texto cresce com a fonte do aparelho.
            mainAxisExtent: 96 + MediaQuery.textScalerOf(context).scale(60),
          ),
          itemBuilder: (_, i) => _TrackTile(
            track: others[i],
            progress: progress?.tracks
                .where((p) => p.trackId == others[i].id)
                .firstOrNull,
          ),
        ),
      ],
    );
  }
}

class _FeaturedTrack extends ConsumerWidget {
  const _FeaturedTrack({required this.track});
  final TrackSummary track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(trackDetailProvider(track.id));
    final next = detail.value == null ? null : nextLesson(detail.value!.lessons);
    final allDone = next != null && next.completed;
    final theme = Theme.of(context);

    return Material(
      color: track.color.withValues(alpha: 0.16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        side: BorderSide(color: track.color, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        onTap: () => context.push(Routes.track(track.id)),
        child: Padding(
          padding: const EdgeInsets.all(Gaps.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(track.emoji, style: const TextStyle(fontSize: 40)),
                  const SizedBox(width: Gaps.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(track.description),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gaps.m),
              if (next != null)
                Text(
                  '${allDone ? 'Revisar' : 'Próxima'}: ${next.title}',
                  style: theme.textTheme.bodyMedium,
                ),
              const SizedBox(height: Gaps.s),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => next != null
                      ? context.push(Routes.lesson(next.id))
                      : context.push(Routes.track(track.id)),
                  child: Text(
                    next == null
                        ? 'Abrir trilha'
                        : (allDone ? 'Revisar' : 'Continuar'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({required this.track, required this.progress});
  final TrackSummary track;
  final TrackProgress? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = progress?.completed ?? 0;
    final total = progress?.total ?? track.lessonCount;
    return Card(
      child: InkWell(
        onTap: () => context.push(Routes.track(track.id)),
        child: Padding(
          padding: const EdgeInsets.all(Gaps.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: track.color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                ),
                alignment: Alignment.center,
                child: Text(track.emoji, style: const TextStyle(fontSize: 26)),
              ),
              const Spacer(),
              Text(
                track.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$done/$total lições',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyGoalCard extends StatelessWidget {
  const _DailyGoalCard({required this.dailyXp, required this.dailyGoal});

  final int dailyXp;
  final int dailyGoal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reached = dailyXp >= dailyGoal;
    final text = '$dailyXp de $dailyGoal XP';
    return Card(
      child: Semantics(
        container: true,
        label: reached ? 'Meta do dia batida: $text' : 'Meta do dia: $text',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.all(Gaps.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: Gaps.s,
                children: [
                  Text(
                    'Meta do dia',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(text, style: theme.textTheme.titleMedium),
                ],
              ),
              const SizedBox(height: Gaps.s),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: dailyGoal <= 0
                      ? 0
                      : (dailyXp / dailyGoal).clamp(0.0, 1.0),
                  minHeight: 12,
                ),
              ),
              if (reached) ...[
                const SizedBox(height: Gaps.s),
                const Text('Meta batida! Mandou muito bem. 🎯'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        minTileHeight: 64,
        leading: const Icon(Icons.replay_rounded),
        title: Text('Revisar palavras ($count)'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push(Routes.review),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.emoji,
    required this.value,
    required this.unit,
    required this.semantics,
  });

  final String emoji;
  final String value;
  final String unit;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: '$semantics: $value',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: Gaps.m, vertical: Gaps.s),
        decoration: BoxDecoration(
          color: theme.colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: Gaps.s),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 4),
            Text(unit, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
