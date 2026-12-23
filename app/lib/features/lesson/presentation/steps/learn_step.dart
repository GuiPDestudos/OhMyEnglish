import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/speech/tts_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../images/presentation/web_image.dart';
import '../../domain/lesson.dart';

/// Ver & Ouvir: imagem + som primeiro; o significado só aparece sob demanda.
class LearnStep extends ConsumerStatefulWidget {
  const LearnStep({
    super.key,
    required this.vocab,
    required this.isLast,
    required this.onNext,
  });

  final Vocab vocab;
  final bool isLast;
  final VoidCallback onNext;

  @override
  ConsumerState<LearnStep> createState() => _LearnStepState();
}

class _LearnStepState extends ConsumerState<LearnStep> {
  bool _showMeaning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _speak());
  }

  void _speak() {
    if (!mounted) return;
    speakSafely(ref.read(ttsProvider), widget.vocab.term);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = widget.vocab;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: Gaps.s),
                WebImage(
                  query: v.imageQuery,
                  emoji: v.emoji,
                  label: 'Imagem de: ${v.term}',
                  size: 240,
                ),
                const SizedBox(height: Gaps.l),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        v.term,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: Gaps.s),
                    IconButton.filledTonal(
                      tooltip: 'Ouvir de novo',
                      iconSize: 28,
                      constraints:
                          const BoxConstraints(minWidth: 48, minHeight: 48),
                      icon: const Icon(Icons.volume_up_rounded),
                      onPressed: _speak,
                    ),
                  ],
                ),
                const SizedBox(height: Gaps.m),
                Text(
                  v.example,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
                ),
                const SizedBox(height: Gaps.l),
                if (_showMeaning)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(Gaps.m),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                    ),
                    child: Text(
                      v.meaningPt,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  )
                else
                  TextButton.icon(
                    onPressed: () => setState(() => _showMeaning = true),
                    icon: const Icon(Icons.translate_rounded),
                    label: const Text('Mostrar significado'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gaps.m),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: widget.onNext,
            child: Text(widget.isLast ? 'Ir para a conversa' : 'Próximo'),
          ),
        ),
      ],
    );
  }
}
