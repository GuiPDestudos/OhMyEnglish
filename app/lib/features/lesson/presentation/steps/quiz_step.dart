import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/speech/tts_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../images/presentation/web_image.dart';
import '../../domain/lesson.dart';
import 'feedback_banner.dart';

/// Uma questão do quiz. Chame [onContinue] com a resposta escolhida só depois
/// do feedback (toque em "Continuar").
class QuizStep extends ConsumerStatefulWidget {
  const QuizStep({
    super.key,
    required this.lesson,
    required this.question,
    required this.onContinue,
  });

  final Lesson lesson;
  final QuizQuestion question;
  final void Function(String answer) onContinue;

  @override
  ConsumerState<QuizStep> createState() => _QuizStepState();
}

class _QuizStepState extends ConsumerState<QuizStep> {
  String? _selected;

  QuizQuestion get q => widget.question;
  Vocab get vocab => widget.lesson.vocabById(q.vocabId);
  bool get _answered => _selected != null;

  @override
  void initState() {
    super.initState();
    if (q.type == QuizType.audioToImage) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _speak());
    }
  }

  void _speak() {
    if (!mounted) return;
    speakSafely(ref.read(ttsProvider), vocab.term);
  }

  void _select(String value) {
    if (_answered) return;
    try {
      final f = value == q.answer
          ? HapticFeedback.lightImpact()
          : HapticFeedback.mediumImpact();
      unawaited(f.catchError((_) {}));
    } catch (_) {}
    setState(() => _selected = value);
  }

  String get _answerLabel => q.type == QuizType.audioToImage
      ? widget.lesson.vocabById(q.answer).term
      : q.answer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final correct = _selected == q.answer;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _prompt(theme),
                const SizedBox(height: Gaps.l),
                if (q.type == QuizType.audioToImage) _imageGrid() else _textOptions(),
                if (_answered) ...[
                  const SizedBox(height: Gaps.m),
                  FeedbackBanner(
                    correct: correct,
                    text: correct
                        ? 'Isso aí! Mandou bem.'
                        : 'Quase! A resposta certa é "$_answerLabel".',
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_answered) ...[
          const SizedBox(height: Gaps.m),
          FilledButton(
            onPressed: () => widget.onContinue(_selected!),
            child: const Text('Continuar'),
          ),
        ],
      ],
    );
  }

  Widget _prompt(ThemeData theme) {
    switch (q.type) {
      case QuizType.imageToWord:
        return Column(
          children: [
            Center(
              child: WebImage(
                query: vocab.imageQuery,
                emoji: vocab.emoji,
                label: 'Imagem da pergunta',
                size: 200,
              ),
            ),
            const SizedBox(height: Gaps.m),
            Text(
              q.prompt,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
          ],
        );
      case QuizType.audioToImage:
        return Column(
          children: [
            IconButton.filled(
              tooltip: 'Ouvir de novo',
              iconSize: 40,
              constraints: const BoxConstraints(minWidth: 72, minHeight: 72),
              icon: const Icon(Icons.volume_up_rounded),
              onPressed: _speak,
            ),
            const SizedBox(height: Gaps.m),
            Text(
              q.prompt,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
          ],
        );
      case QuizType.fillBlank:
        final parts = q.prompt.split('___');
        final style = theme.textTheme.headlineSmall;
        return Text.rich(
          TextSpan(
            style: style,
            children: [
              TextSpan(text: parts.first),
              TextSpan(
                text: _answered ? _selected : '_____',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: _answered
                      ? (_selected == q.answer
                          ? AppColors.success
                          : AppColors.error)
                      : theme.colorScheme.primary,
                ),
              ),
              TextSpan(text: parts.length > 1 ? parts.sublist(1).join('___') : ''),
            ],
          ),
          textAlign: TextAlign.center,
        );
    }
  }

  Widget _textOptions() {
    return Column(
      children: [
        for (final o in q.options) ...[
          _OptionButton(
            label: o,
            state: _stateOf(o),
            onTap: () => _select(o),
          ),
          const SizedBox(height: Gaps.s),
        ],
      ],
    );
  }

  _OptionState _stateOf(String option) {
    if (!_answered) return _OptionState.idle;
    if (option == q.answer) return _OptionState.correct;
    if (option == _selected) return _OptionState.wrong;
    return _OptionState.dimmed;
  }

  Widget _imageGrid() {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: Gaps.s,
      crossAxisSpacing: Gaps.s,
      children: [
        for (var i = 0; i < q.options.length; i++)
          _ImageOption(
            key: Key('quiz-option-${q.options[i]}'),
            vocab: widget.lesson.vocabById(q.options[i]),
            index: i,
            state: _stateOf(q.options[i]),
            onTap: () => _select(q.options[i]),
          ),
      ],
    );
  }
}

enum _OptionState { idle, correct, wrong, dimmed }

Color? _borderFor(_OptionState s) => switch (s) {
      _OptionState.correct => AppColors.success,
      _OptionState.wrong => AppColors.error,
      _ => null,
    };

class _OptionButton extends StatelessWidget {
  const _OptionButton({
    required this.label,
    required this.state,
    required this.onTap,
  });

  final String label;
  final _OptionState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = _borderFor(state);
    return Opacity(
      opacity: state == _OptionState.dimmed ? 0.5 : 1,
      child: OutlinedButton(
        onPressed: state == _OptionState.idle ? onTap : null,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          side: color == null ? null : BorderSide(color: color, width: 2),
          backgroundColor: color?.withValues(alpha: 0.12),
          disabledForegroundColor:
              color ?? Theme.of(context).colorScheme.onSurface,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: Text(label, textAlign: TextAlign.center)),
            if (state == _OptionState.correct) ...[
              const SizedBox(width: Gaps.s),
              const Icon(Icons.check_circle_rounded, color: AppColors.success),
            ],
            if (state == _OptionState.wrong) ...[
              const SizedBox(width: Gaps.s),
              const Icon(Icons.cancel_rounded, color: AppColors.error),
            ],
          ],
        ),
      ),
    );
  }
}

class _ImageOption extends StatelessWidget {
  const _ImageOption({
    super.key,
    required this.vocab,
    required this.index,
    required this.state,
    required this.onTap,
  });

  final Vocab vocab;
  final int index;
  final _OptionState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = _borderFor(state);
    return Opacity(
      opacity: state == _OptionState.dimmed ? 0.5 : 1,
      child: Semantics(
        button: true,
        label: 'Opção ${index + 1}',
        excludeSemantics: true,
        onTap: state == _OptionState.idle ? onTap : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radius),
          onTap: state == _OptionState.idle ? onTap : null,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radius + 4),
              border: Border.all(
                color: color ?? Colors.transparent,
                width: 3,
              ),
            ),
            child: LayoutBuilder(
              builder: (_, c) => Center(
                child: WebImage(
                  query: vocab.imageQuery,
                  emoji: vocab.emoji,
                  label: 'Opção ${index + 1}',
                  size: (c.biggest.shortestSide).clamp(48, 220),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
