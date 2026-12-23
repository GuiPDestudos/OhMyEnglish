import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../auth/presentation/login_screen.dart' show authErrorMessage;
import '../../tracks/data/tracks_repository.dart';
import '../../tracks/domain/track.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  String? _selected;
  bool _saving = false;

  Future<void> _confirm() async {
    final id = _selected;
    if (id == null || _saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(authControllerProvider.notifier).selectTrack(id);
      if (mounted) context.go(Routes.home);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(authErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracks = ref.watch(tracksProvider);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Gaps.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: Gaps.m),
              Text(
                'O que você quer aprender primeiro?',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: Gaps.s),
              Text(
                'Escolha sua trilha principal. Você pode trocar depois.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: Gaps.m),
              Expanded(
                child: AsyncView<List<TrackSummary>>(
                  value: tracks,
                  onRetry: () => ref.invalidate(tracksProvider),
                  isEmpty: (l) => l.isEmpty,
                  emptyText: 'Nenhuma trilha disponível no momento.',
                  data: (list) => ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: Gaps.s),
                    itemBuilder: (_, i) => _TrackOption(
                      track: list[i],
                      selected: list[i].id == _selected,
                      onTap: _saving
                          ? null
                          : () => setState(() => _selected = list[i].id),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Gaps.m),
              FilledButton(
                onPressed: _selected == null || _saving ? null : _confirm,
                child: _saving
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      )
                    : const Text('Começar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackOption extends StatelessWidget {
  const _TrackOption({
    required this.track,
    required this.selected,
    required this.onTap,
  });

  final TrackSummary track;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${track.title}. ${track.description}',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected
            ? track.color.withValues(alpha: 0.16)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radius),
          side: BorderSide(
            color: selected ? track.color : Colors.transparent,
            width: 2,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radius),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.all(Gaps.m),
              child: Row(
                children: [
                  Text(track.emoji, style: const TextStyle(fontSize: 32)),
                  const SizedBox(width: Gaps.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(track.description, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_circle_rounded, color: track.color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
