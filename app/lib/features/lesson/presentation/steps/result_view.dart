import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/lesson.dart';
import '../../domain/lesson_session.dart';
import '../lesson_controller.dart';

class ResultView extends ConsumerStatefulWidget {
  const ResultView({super.key, required this.lessonId, required this.session});

  final String lessonId;
  final LessonSession session;

  @override
  ConsumerState<ResultView> createState() => _ResultViewState();
}

class _ResultViewState extends ConsumerState<ResultView> {
  @override
  void initState() {
    super.initState();
    // Envia o resultado assim que a tela de resultado aparece.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(lessonSubmitProvider(widget.lessonId).notifier);
      final current = ref.read(lessonSubmitProvider(widget.lessonId));
      if (current.value == null && !current.isLoading && !current.hasError) {
        notifier.submit();
      }
    });
  }

  void _again() {
    ref.invalidate(lessonSubmitProvider(widget.lessonId));
    ref.invalidate(lessonControllerProvider(widget.lessonId));
  }

  void _backToTrack() {
    final trackId = widget.session.lesson.trackId;
    context.go(Routes.home);
    context.push(Routes.track(trackId));
  }

  @override
  Widget build(BuildContext context) {
    final submit = ref.watch(lessonSubmitProvider(widget.lessonId));
    final theme = Theme.of(context);

    if (submit.hasError) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 64),
              const SizedBox(height: Gaps.m),
              Text(
                'Aula concluída! Mas não conseguimos salvar seu resultado.',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: Gaps.s),
              Text(messageFor(submit.error!), textAlign: TextAlign.center),
              const SizedBox(height: Gaps.l),
              FilledButton.icon(
                onPressed: () =>
                    ref.read(lessonSubmitProvider(widget.lessonId).notifier).submit(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tentar de novo'),
              ),
            ],
          ),
        ),
      );
    }

    final result = submit.value;
    if (submit.isLoading || result == null) {
      return Center(
        child: Semantics(
          label: 'Salvando resultado',
          child: const CircularProgressIndicator(),
        ),
      );
    }
    return _ResultContent(
      result: result,
      onNext: result.unlockedLessonId == null
          ? null
          : () => context.pushReplacement(Routes.lesson(result.unlockedLessonId!)),
      onBack: _backToTrack,
      onAgain: _again,
    );
  }
}

class _ResultContent extends StatelessWidget {
  const _ResultContent({
    required this.result,
    required this.onNext,
    required this.onBack,
    required this.onAgain,
  });

  final LessonResult result;
  final VoidCallback? onNext;
  final VoidCallback onBack;
  final VoidCallback onAgain;

  String get _headline => switch (result.stars) {
        3 => 'Perfeito! 🎉',
        2 => 'Muito bem! 👏',
        1 => 'Boa, você passou! 👍',
        _ => 'Quase lá! Vamos de novo?',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _headline,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: Gaps.l),
            Semantics(
              label: '${result.stars} de 3 estrelas',
              excludeSemantics: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 3; i++)
                    _AnimatedStar(filled: i <= result.stars, delayIndex: i),
                ],
              ),
            ),
            const SizedBox(height: Gaps.l),
            Text(
              'Você acertou ${result.correct} de ${result.total}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: Gaps.s),
            Text(
              '+${result.xpEarned} XP',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: Gaps.s),
            Text(
              '🔥 Sequência: ${result.streak} ${result.streak == 1 ? 'dia' : 'dias'}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: Gaps.s),
            Text(
              result.dailyXp >= result.dailyGoal
                  ? 'Meta do dia batida! 🎯 ${result.dailyXp}/${result.dailyGoal} XP'
                  : 'Meta do dia: ${result.dailyXp}/${result.dailyGoal} XP',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: Gaps.l),
            if (onNext != null) ...[
              FilledButton(onPressed: onNext, child: const Text('Próxima lição')),
              const SizedBox(height: Gaps.s),
            ],
            if (onNext != null)
              OutlinedButton(onPressed: onBack, child: const Text('Voltar à trilha'))
            else
              FilledButton(onPressed: onBack, child: const Text('Voltar à trilha')),
            const SizedBox(height: Gaps.s),
            TextButton(onPressed: onAgain, child: const Text('Refazer')),
          ],
        ),
      ),
    );
  }
}

class _AnimatedStar extends StatelessWidget {
  const _AnimatedStar({required this.filled, required this.delayIndex});

  final bool filled;
  final int delayIndex;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 350 + delayIndex * 250),
      curve: Curves.elasticOut,
      builder: (_, t, child) => Transform.scale(scale: t.clamp(0.0, 1.4), child: child),
      child: Icon(
        filled ? Icons.star_rounded : Icons.star_outline_rounded,
        size: 64,
        color: filled
            ? const Color(0xFFFFB400)
            : Theme.of(context).colorScheme.outline,
      ),
    );
  }
}
