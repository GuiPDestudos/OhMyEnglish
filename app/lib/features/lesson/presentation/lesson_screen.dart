import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/async_view.dart';
import '../domain/lesson_session.dart';
import 'lesson_controller.dart';
import 'steps/conversation_step.dart';
import 'steps/dialogue_step.dart';
import 'steps/learn_step.dart';
import 'steps/quiz_step.dart';
import 'steps/result_view.dart';

class LessonScreen extends ConsumerWidget {
  const LessonScreen({super.key, required this.lessonId});

  final String lessonId;

  Future<void> _confirmExit(BuildContext context) async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair da aula?'),
        content: const Text('Seu progresso nesta aula será perdido.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Continuar aula'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (leave == true && context.mounted) {
      context.canPop() ? context.pop() : context.go(Routes.home);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(lessonControllerProvider(lessonId));
    final session = value.value;
    final finished = session?.phase == LessonPhase.finished;

    return PopScope(
      canPop: finished || session == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit(context);
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: 'Sair da aula',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => finished || session == null
                ? (context.canPop() ? context.pop() : context.go(Routes.home))
                : _confirmExit(context),
          ),
          title: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Semantics(
              label: 'Progresso da aula',
              value: '${((session?.progress ?? 0) * 100).round()}%',
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: session?.progress ?? 0),
                duration: const Duration(milliseconds: 300),
                builder: (_, v, _) =>
                    LinearProgressIndicator(value: v, minHeight: 12),
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: AsyncView<LessonSession>(
            value: value,
            onRetry: () => ref.invalidate(lessonControllerProvider(lessonId)),
            data: (s) => Padding(
              padding: const EdgeInsets.all(Gaps.m),
              child: switch (s.phase) {
                LessonPhase.learn => LearnStep(
                    key: ValueKey('learn-${s.learnIndex}'),
                    vocab: s.currentVocab,
                    isLast: s.learnIndex == s.lesson.vocab.length - 1,
                    onNext: ref
                        .read(lessonControllerProvider(lessonId).notifier)
                        .nextCard,
                  ),
                LessonPhase.dialogue => DialogueStep(
                    lesson: s.lesson,
                    node: s.currentNode,
                    wrongFeedback: s.lastFeedback,
                    onChoose: ref
                        .read(lessonControllerProvider(lessonId).notifier)
                        .chooseOption,
                  ),
                LessonPhase.conversation => ConversationStep(
                    session: s,
                    onAttempt: ref
                        .read(lessonControllerProvider(lessonId).notifier)
                        .attemptTurn,
                    onNext: ref
                        .read(lessonControllerProvider(lessonId).notifier)
                        .nextTurn,
                  ),
                LessonPhase.quiz => QuizStep(
                    key: ValueKey('quiz-${s.currentQuestion.id}'),
                    lesson: s.lesson,
                    question: s.currentQuestion,
                    onContinue: ref
                        .read(lessonControllerProvider(lessonId).notifier)
                        .answerQuiz,
                  ),
                LessonPhase.finished => ResultView(
                    lessonId: lessonId,
                    session: s,
                  ),
              },
            ),
          ),
        ),
      ),
    );
  }
}
