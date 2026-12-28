import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../auth/domain/user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../auth/presentation/login_screen.dart' show authErrorMessage;
import '../../tracks/data/tracks_repository.dart';
import '../../tracks/domain/track.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    await ref.read(authControllerProvider.notifier).logout();
    if (context.mounted) context.go(Routes.login);
  }

  Future<void> _changeTrack(
    BuildContext context,
    WidgetRef ref,
    List<TrackSummary> tracks,
    String? currentId,
  ) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final t in tracks)
              ListTile(
                minTileHeight: 56,
                leading: Text(t.emoji, style: const TextStyle(fontSize: 28)),
                title: Text(t.title),
                trailing: t.id == currentId
                    ? const Icon(Icons.check_circle_rounded)
                    : null,
                onTap: () => Navigator.pop(ctx, t.id),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == currentId || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(authControllerProvider.notifier).selectTrack(picked);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Trilha principal alterada.')));
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(authErrorMessage(e))));
    }
  }

  Future<void> _changeGoal(
    BuildContext context,
    WidgetRef ref,
    int goal,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(authControllerProvider.notifier).setDailyGoal(goal);
      if (!context.mounted) return;
      ref.invalidate(progressProvider);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Meta diária alterada.')));
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(authErrorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final tracks = ref.watch(tracksProvider);
    final progress = ref.watch(progressProvider);

    void retry() {
      ref.invalidate(tracksProvider);
      ref.invalidate(progressProvider);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: SafeArea(
        child: AsyncView<List<TrackSummary>>(
          value: tracks,
          onRetry: retry,
          data: (trackList) => AsyncView<Progress>(
            value: progress,
            onRetry: retry,
            data: (p) => ListView(
              padding: const EdgeInsets.all(Gaps.m),
              children: [
                if (user != null) _Header(user: user),
                const SizedBox(height: Gaps.m),
                Row(
                  children: [
                    Expanded(
                      child: _Stat(emoji: '⭐', value: '${p.xp}', label: 'XP'),
                    ),
                    const SizedBox(width: Gaps.s),
                    Expanded(
                      child: _Stat(
                        emoji: '🔥',
                        value: '${p.streak}',
                        label: 'Sequência (dias)',
                      ),
                    ),
                    const SizedBox(width: Gaps.s),
                    Expanded(
                      child: _Stat(
                        emoji: '✅',
                        value: '${p.lessonsCompleted}',
                        label: 'Lições',
                      ),
                    ),
                  ],
                ),
                if (user != null) ...[
                  const SizedBox(height: Gaps.l),
                  Text(
                    'Meta diária',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: Gaps.s),
                  Wrap(
                    spacing: Gaps.s,
                    runSpacing: Gaps.s,
                    children: [
                      for (final (goal, name) in const [
                        (50, 'Leve'),
                        (100, 'Normal'),
                        (200, 'Intenso'),
                      ])
                        ChoiceChip(
                          label: Text('$name · $goal XP'),
                          selected: user.dailyGoal == goal,
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          onSelected: (_) => user.dailyGoal == goal
                              ? null
                              : _changeGoal(context, ref, goal),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: Gaps.l),
                Text(
                  'Progresso por trilha',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: Gaps.s),
                for (final t in trackList)
                  _TrackBar(
                    track: t,
                    progress: p.tracks
                        .where((x) => x.trackId == t.id)
                        .firstOrNull,
                  ),
                const SizedBox(height: Gaps.l),
                OutlinedButton.icon(
                  onPressed: () => _changeTrack(
                    context,
                    ref,
                    trackList,
                    user?.selectedTrackId,
                  ),
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: const Text('Trocar trilha principal'),
                ),
                const SizedBox(height: Gaps.s),
                TextButton.icon(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'OhMyEnglish',
                  ),
                  icon: const Icon(Icons.description_outlined),
                  label: const Text('Licenças'),
                ),
                const SizedBox(height: Gaps.s),
                TextButton.icon(
                  onPressed: () => _logout(context, ref),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sair'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.user});
  final User user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = user.name.trim().isEmpty ? '?' : user.name.trim()[0].toUpperCase();
    return Row(
      children: [
        CircleAvatar(
          radius: 32,
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Text(initial, style: theme.textTheme.headlineSmall),
        ),
        const SizedBox(width: Gaps.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user.name,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(user.email, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.emoji, required this.value, required this.label});
  final String emoji;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Gaps.m, horizontal: Gaps.s),
        child: Column(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 24)),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(label, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _TrackBar extends StatelessWidget {
  const _TrackBar({required this.track, required this.progress});
  final TrackSummary track;
  final TrackProgress? progress;

  @override
  Widget build(BuildContext context) {
    final done = progress?.completed ?? 0;
    final total = progress?.total ?? track.lessonCount;
    final fraction = progress?.fraction ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gaps.s),
      child: Semantics(
        label: '${track.title}: $done de $total lições concluídas',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(track.emoji, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: Gaps.s),
                Expanded(child: Text(track.title)),
                Text('$done/$total'),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 10,
                color: track.color,
                backgroundColor: track.color.withValues(alpha: 0.18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
