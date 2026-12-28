import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/speech/stt_service.dart';
import '../../../../core/speech/tts_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/lesson.dart';
import '../../domain/lesson_session.dart';
import '../../domain/speech_grader.dart';
import 'chat_bubble.dart';
import 'feedback_banner.dart';

void _haptic(bool correct) {
  try {
    final f = correct
        ? HapticFeedback.lightImpact()
        : HapticFeedback.mediumImpact();
    unawaited(f.catchError((_) {}));
  } catch (_) {}
}

/// Conversa roteirizada: o personagem fala, o aluno escolhe (ou fala).
class DialogueStep extends ConsumerStatefulWidget {
  const DialogueStep({
    super.key,
    required this.lesson,
    required this.node,
    required this.wrongFeedback,
    required this.onChoose,
  });

  final Lesson lesson;
  final DialogueNode node;

  /// Último feedback da sessão (só é exibido se for de erro).
  final ChoiceFeedback? wrongFeedback;
  final void Function(String choiceId) onChoose;

  @override
  ConsumerState<DialogueStep> createState() => _DialogueStepState();
}

class _DialogueStepState extends ConsumerState<DialogueStep> {
  final List<(bool, String)> _history = [];
  final Set<String> _wrongIds = {};
  Choice? _pending; // escolha correta aguardando "Continuar"
  bool _showTranslation = false;
  bool _canSpeak = false;
  bool _listening = false;
  String? _micMessage;

  @override
  void initState() {
    super.initState();
    if (widget.lesson.speakingEnabled) {
      ref.read(sttProvider).available().then((ok) {
        if (mounted) setState(() => _canSpeak = ok);
      }, onError: (_) {});
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _speakNode());
  }

  void _speakNode() {
    if (!mounted) return;
    speakSafely(ref.read(ttsProvider), widget.node.text);
  }

  void _choose(Choice c) {
    if (_pending != null) return;
    if (_wrongIds.contains(c.id)) return;
    _haptic(c.correct);
    setState(() => _micMessage = null);
    if (c.correct) {
      setState(() => _pending = c);
    } else {
      setState(() => _wrongIds.add(c.id));
      widget.onChoose(c.id);
    }
  }

  void _continue() {
    final c = _pending;
    if (c == null) return;
    setState(() {
      _history
        ..add((false, widget.node.text))
        ..add((true, c.text));
      _pending = null;
      _wrongIds.clear();
      _showTranslation = false;
      _micMessage = null;
    });
    widget.onChoose(c.id);
  }

  Future<void> _speakAnswer() async {
    if (_listening || _pending != null) return;
    setState(() {
      _listening = true;
      _micMessage = null;
    });
    String? heard;
    try {
      heard = await ref.read(sttProvider).listenOnce();
    } catch (_) {
      heard = null;
    }
    if (!mounted) return;
    setState(() => _listening = false);

    // Só vale a frase inteira e certa: gramática errada não passa.
    Choice? match;
    var almost = false;
    if (heard != null) {
      for (final c in widget.node.choices) {
        final grade = gradeSpeech(heard, [c.text]);
        if (grade.exact) {
          match = c;
          break;
        }
        almost = almost || grade.close;
      }
    }
    if (match != null) {
      _choose(match);
    } else {
      setState(
        () => _micMessage = almost
            ? 'Quase! Tente falar a frase inteira.'
            : 'Não entendi, tente de novo ou toque numa opção.',
      );
    }
  }

  @override
  void didUpdateWidget(DialogueStep old) {
    super.didUpdateWidget(old);
    if (old.node.id != widget.node.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _speakNode());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = widget.lesson.dialogue!;
    final wrong = widget.wrongFeedback;
    final showWrong = _wrongIds.isNotEmpty && wrong != null && !wrong.correct;

    return Column(
      children: [
        Expanded(
          child: ListView(
            children: [
              Container(
                padding: const EdgeInsets.all(Gaps.s + 4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                ),
                child: Text(d.settingPt, textAlign: TextAlign.center),
              ),
              const SizedBox(height: Gaps.m),
              for (final (isUser, text) in _history)
                ChatBubble(
                  text: text,
                  isUser: isUser,
                  emoji: d.characterEmoji,
                  name: d.characterName,
                  faded: true,
                ),
              ChatBubble(
                text: widget.node.text,
                isUser: false,
                emoji: d.characterEmoji,
                name: d.characterName,
                trailing: IconButton(
                  tooltip: 'Ouvir de novo',
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                  icon: const Icon(Icons.volume_up_rounded),
                  onPressed: _speakNode,
                ),
              ),
              if (_showTranslation)
                Padding(
                  padding: const EdgeInsets.only(left: 56, bottom: Gaps.s),
                  child: Text(
                    widget.node.translationPt,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _showTranslation = true),
                    child: const Text('Mostrar tradução'),
                  ),
                ),
              const SizedBox(height: Gaps.s),
              for (final c in widget.node.choices) ...[
                _ChoiceButton(
                  choice: c,
                  selectedCorrect: _pending?.id == c.id,
                  wrong: _wrongIds.contains(c.id),
                  enabled: _pending == null,
                  onTap: () => _choose(c),
                ),
                const SizedBox(height: Gaps.s),
              ],
              if (widget.lesson.speakingEnabled && _canSpeak && _pending == null)
                Padding(
                  padding: const EdgeInsets.only(top: Gaps.s),
                  child: OutlinedButton.icon(
                    onPressed: _listening ? null : _speakAnswer,
                    icon: Icon(_listening ? Icons.hearing_rounded : Icons.mic_rounded),
                    label: Text(_listening ? 'Ouvindo...' : 'Falar'),
                  ),
                ),
              if (_micMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: Gaps.s),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _micMessage!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ),
              const SizedBox(height: Gaps.m),
              if (_pending != null)
                FeedbackBanner(correct: true, text: _pending!.feedbackPt)
              else if (showWrong)
                FeedbackBanner(correct: false, text: wrong.feedbackPt),
            ],
          ),
        ),
        if (_pending != null) ...[
          const SizedBox(height: Gaps.m),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _continue, child: const Text('Continuar')),
          ),
        ],
      ],
    );
  }
}

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({
    required this.choice,
    required this.selectedCorrect,
    required this.wrong,
    required this.enabled,
    required this.onTap,
  });

  final Choice choice;
  final bool selectedCorrect;
  final bool wrong;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selectedCorrect
        ? AppColors.success
        : wrong
            ? AppColors.error
            : null;
    return OutlinedButton(
      onPressed: enabled && !wrong ? onTap : null,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        alignment: Alignment.centerLeft,
        side: color == null ? null : BorderSide(color: color, width: 2),
        backgroundColor: color?.withValues(alpha: 0.12),
        disabledForegroundColor: wrong ? AppColors.error : null,
      ),
      child: Row(
        children: [
          Expanded(child: Text(choice.text, textAlign: TextAlign.start)),
          if (selectedCorrect)
            const Icon(Icons.check_circle_rounded, color: AppColors.success),
          if (wrong) const Icon(Icons.cancel_rounded, color: AppColors.error),
        ],
      ),
    );
  }
}
