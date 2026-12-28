import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../images/presentation/web_image.dart';
import '../../lesson/presentation/steps/feedback_banner.dart';
import '../domain/review.dart';
import 'review_controller.dart';

const emptyReviewMessage = 'Nada para revisar';

/// Revisão das palavras que o aluno errou nos quizzes.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  final List<ReviewAnswer> _answers = [];
  String? _selected;

  void _select(ReviewItem item, String option) {
    if (_selected != null) return;
    try {
      final f = option == item.term
          ? HapticFeedback.lightImpact()
          : HapticFeedback.mediumImpact();
      unawaited(f.catchError((_) {}));
    } catch (_) {}
    setState(() => _selected = option);
  }

  void _continue(ReviewItem item, int total) {
    setState(() {
      _answers.add((
        lessonId: item.lessonId,
        vocabId: item.vocabId,
        answer: _selected!,
      ));
      _selected = null;
    });
    if (_answers.length >= total) _send();
  }

  void _send() =>
      ref.read(reviewSubmitProvider.notifier).submit(List.of(_answers));

  void _restart() {
    setState(() {
      _answers.clear();
      _selected = null;
    });
    ref.invalidate(reviewSubmitProvider);
    ref.invalidate(reviewItemsProvider);
  }

  void _close() => context.canPop() ? context.pop() : context.go(Routes.home);

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(reviewItemsProvider);
    final submit = ref.watch(reviewSubmitProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Revisar palavras')),
      body: SafeArea(
        child: AsyncView<List<ReviewItem>>(
          // Ao pedir mais palavras, não mostrar a lista anterior.
          value: items.isLoading ? const AsyncLoading() : items,
          onRetry: () => ref.invalidate(reviewItemsProvider),
          isEmpty: (l) => l.isEmpty,
          emptyText: emptyReviewMessage,
          data: (list) => Padding(
            padding: const EdgeInsets.all(Gaps.m),
            child: _answers.length >= list.length
                ? _outcome(submit)
                : _card(list[_answers.length], list.length),
          ),
        ),
      ),
    );
  }

  Widget _card(ReviewItem item, int total) {
    final theme = Theme.of(context);
    final answered = _selected != null;
    final correct = _selected == item.term;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${_answers.length + 1} de $total',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: Gaps.s),
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey('review-${_answers.length}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: WebImage(
                    query: item.imageQuery,
                    emoji: item.emoji,
                    label: 'Imagem da palavra',
                    size: 180,
                  ),
                ),
                const SizedBox(height: Gaps.m),
                Text(
                  item.meaningPt,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: Gaps.m),
                for (final option in item.options) ...[
                  _Option(
                    label: option,
                    correct: answered && option == item.term,
                    wrong: answered && option == _selected && !correct,
                    onTap: answered ? null : () => _select(item, option),
                  ),
                  const SizedBox(height: Gaps.s),
                ],
                if (answered)
                  FeedbackBanner(
                    correct: correct,
                    text: correct
                        ? 'Isso aí! ${item.example}'
                        : 'Quase! A resposta certa é "${item.term}". '
                            '${item.example}',
                  ),
              ],
            ),
          ),
        ),
        if (answered) ...[
          const SizedBox(height: Gaps.m),
          FilledButton(
            onPressed: () => _continue(item, total),
            child: const Text('Continuar'),
          ),
        ],
      ],
    );
  }

  Widget _outcome(AsyncValue<ReviewResult?> submit) {
    final theme = Theme.of(context);
    final result = submit.value;
    final List<Widget> children;
    if (submit.hasError && !submit.isLoading) {
      children = [
        const Icon(Icons.cloud_off_rounded, size: 64),
        const SizedBox(height: Gaps.m),
        Text(
          'Não conseguimos salvar sua revisão.',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: Gaps.s),
        Text(messageFor(submit.error!), textAlign: TextAlign.center),
        const SizedBox(height: Gaps.l),
        FilledButton.icon(
          onPressed: _send,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Tentar de novo'),
        ),
      ];
    } else if (submit.isLoading || result == null) {
      return Center(
        child: Semantics(
          label: 'Salvando revisão',
          child: const CircularProgressIndicator(),
        ),
      );
    } else {
      children = [
        Text(
          'Revisão concluída! 👏',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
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
          'Meta do dia: ${result.dailyXp}/${result.dailyGoal} XP',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: Gaps.l),
        if (result.remaining > 0) ...[
          OutlinedButton(
            onPressed: _restart,
            child: Text('Revisar mais (${result.remaining})'),
          ),
          const SizedBox(height: Gaps.s),
        ],
        FilledButton(onPressed: _close, child: const Text('Voltar')),
      ];
    }
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.correct,
    required this.wrong,
    required this.onTap,
  });

  final String label;
  final bool correct;
  final bool wrong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = correct
        ? AppColors.success
        : wrong
            ? AppColors.error
            : null;
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        side: color == null ? null : BorderSide(color: color, width: 2),
        backgroundColor: color?.withValues(alpha: 0.12),
        disabledForegroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(child: Text(label, textAlign: TextAlign.center)),
          if (color != null) ...[
            const SizedBox(width: Gaps.s),
            Icon(
              correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
              color: color,
              semanticLabel: correct ? 'certa' : 'errada',
            ),
          ],
        ],
      ),
    );
  }
}
