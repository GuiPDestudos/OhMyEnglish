import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/speech/stt_service.dart';
import '../../../../core/speech/tts_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/lesson_session.dart';
import '../../domain/speech_grader.dart';
import 'chat_bubble.dart';
import 'feedback_banner.dart';

const noMicMessage = 'Sem microfone por aqui. Digite sua resposta em inglês.';
const nothingHeardMessage =
    'Não ouvi nada. Tente de novo ou digite a resposta.';

/// Aula de conversação: o personagem pergunta e o aluno responde falando (ou
/// digitando), sem opções na tela.
class ConversationStep extends ConsumerStatefulWidget {
  const ConversationStep({
    super.key,
    required this.session,
    required this.onAttempt,
    required this.onNext,
  });

  final LessonSession session;
  final void Function(String heard) onAttempt;
  final VoidCallback onNext;

  @override
  ConsumerState<ConversationStep> createState() => _ConversationStepState();
}

class _ConversationStepState extends ConsumerState<ConversationStep> {
  // Guardados porque o `ref` não pode ser usado no dispose.
  late final SttService _stt;
  late final TtsService _tts;
  final _input = TextEditingController();
  final _scroll = ScrollController();

  /// `null` enquanto não se sabe se há reconhecimento de voz.
  bool? _micAvailable;
  bool _typing = false;
  bool _listening = false;
  bool _showTranslation = false;
  bool _showHint = false;
  String? _notice;

  /// Invalida o resultado de uma escuta abandonada.
  int _listenId = 0;

  @override
  void initState() {
    super.initState();
    _stt = ref.read(sttProvider);
    _tts = ref.read(ttsProvider);
    if (widget.session.lesson.speakingEnabled) {
      _stt.available().then(_setMic, onError: (_) => _setMic(false));
    } else {
      _micAvailable = false;
      _typing = true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _speakTurn());
  }

  void _setMic(bool available) {
    if (!mounted) return;
    setState(() {
      _micAvailable = available;
      if (!available) _typing = true;
    });
  }

  @override
  void didUpdateWidget(ConversationStep old) {
    super.didUpdateWidget(old);
    final turnChanged = old.session.turnIndex != widget.session.turnIndex;
    if (turnChanged) {
      _showTranslation = false;
      _showHint = false;
      _notice = null;
      _input.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) => _speakTurn());
    }
    if (turnChanged || old.session.attempts != widget.session.attempts) {
      _scrollToEnd();
    }
  }

  @override
  void dispose() {
    if (_listening) unawaited(_stt.cancel().catchError((_) {}));
    unawaited(_tts.stop().catchError((_) {}));
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _speak(String text) {
    // Nunca tocar áudio com o microfone aberto.
    if (!mounted || _listening) return;
    speakSafely(_tts, text);
  }

  void _speakTurn() {
    if (!mounted || widget.session.phase != LessonPhase.conversation) return;
    _speak(widget.session.currentTurn.text);
  }

  void _submit(String heard) {
    if (widget.session.turnResolved || speechTokens(heard).isEmpty) return;
    final correct =
        gradeSpeech(heard, widget.session.currentTurn.answers).exact;
    try {
      final f = correct
          ? HapticFeedback.lightImpact()
          : HapticFeedback.mediumImpact();
      unawaited(f.catchError((_) {}));
    } catch (_) {}
    setState(() => _notice = null);
    _input.clear();
    widget.onAttempt(heard);
  }

  Future<void> _listen() async {
    if (_listening || widget.session.turnResolved) return;
    final id = ++_listenId;
    setState(() {
      _listening = true;
      _notice = null;
    });
    String? heard;
    try {
      await _tts.stop();
    } catch (_) {}
    try {
      if (mounted && id == _listenId) heard = await _stt.listenOnce();
    } catch (_) {
      heard = null;
    }
    if (!mounted || id != _listenId) return;
    setState(() => _listening = false);
    if (heard == null || speechTokens(heard).isEmpty) {
      setState(() => _notice = nothingHeardMessage);
      return;
    }
    _submit(heard);
  }

  void _useKeyboard() {
    if (_listening) {
      _listenId++;
      unawaited(_stt.cancel().catchError((_) {}));
    }
    setState(() {
      _listening = false;
      _typing = true;
      _notice = null;
    });
  }

  void _useMic() {
    FocusScope.of(context).unfocus();
    setState(() {
      _typing = false;
      _notice = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.session;
    final talk = s.lesson.conversation!;
    final turn = s.currentTurn;

    Widget bubble(String text, {required bool isUser, bool faded = false}) =>
        ChatBubble(
          text: text,
          isUser: isUser,
          emoji: talk.characterEmoji,
          name: talk.characterName,
          faded: faded,
          trailing: isUser || faded
              ? null
              : IconButton(
                  tooltip: 'Ouvir de novo',
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                  icon: const Icon(Icons.volume_up_rounded),
                  onPressed: _listening ? null : () => _speak(text),
                ),
        );

    final chat = SingleChildScrollView(
      controller: _scroll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(Gaps.s + 4),
            decoration: BoxDecoration(
              color: theme.colorScheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(AppTheme.radius),
            ),
            child: Text(
              talk.settingPt,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onTertiaryContainer),
            ),
          ),
          const SizedBox(height: Gaps.m),
          for (final past in talk.turns.take(s.turnIndex)) ...[
            bubble(past.text, isUser: false, faded: true),
            bubble(s.answers[past.id] ?? '…', isUser: true, faded: true),
          ],
          bubble(turn.text, isUser: false),
          if (_showTranslation)
            Padding(
              padding: const EdgeInsets.only(left: 56, bottom: Gaps.s),
              child: Text(
                turn.translationPt,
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
          _GoalCard(
            goal: turn.goalPt,
            hint: turn.hint,
            showHint: _showHint,
            onHint: s.turnResolved
                ? null
                : () {
                    setState(() => _showHint = true);
                    _scrollToEnd();
                  },
          ),
          if (s.lastGrade != null) ...[
            const SizedBox(height: Gaps.m),
            ..._feedback(theme, s),
          ],
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          Expanded(child: chat),
          const SizedBox(height: Gaps.s),
          // Os controles têm rolagem própria: com fonte grande ou teclado
          // aberto, nada estoura e o campo de texto continua visível.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight * 0.6),
            child: SingleChildScrollView(
              child: SizedBox(width: double.infinity, child: _controls()),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _feedback(ThemeData theme, LessonSession s) {
    final grade = s.lastGrade!;
    final turn = s.currentTurn;
    final said = Text('Você disse: "${s.lastHeard}"');

    if (grade.exact) {
      return [
        said,
        const SizedBox(height: Gaps.s),
        FeedbackBanner(correct: true, text: turn.feedbackPt),
      ];
    }
    if (s.turnResolved) {
      // Sem outra chance: mostra uma forma de dizer e segue.
      final model = grade.close ? grade.bestAnswer : turn.answers.first;
      return [
        said,
        const SizedBox(height: Gaps.s),
        _ModelAnswer(
          text: model.replaceAll('{*}', '…'),
          onListen: () => _speak(model.replaceAll('{*}', '').trim()),
        ),
      ];
    }
    return [
      Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            said,
            const SizedBox(height: Gaps.s),
            if (grade.close)
              _CloseFeedback(grade: grade)
            else
              const FeedbackBanner(
                correct: false,
                text: 'Ainda não... Toque em "Dica" para ver o começo da '
                    'frase.',
              ),
            const SizedBox(height: Gaps.s),
            Text(
              'Tentativa ${s.attempts} de $maxSpeechAttempts',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    ];
  }

  Widget _controls() {
    if (widget.session.turnResolved) {
      return FilledButton(
        onPressed: widget.onNext,
        child: const Text('Continuar'),
      );
    }
    final notice = _notice ?? (_micAvailable == false ? noMicMessage : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notice != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(notice, textAlign: TextAlign.center),
          ),
          const SizedBox(height: Gaps.s),
        ],
        if (_typing) ...[
          TextField(
            controller: _input,
            autofocus: _micAvailable == true,
            textInputAction: TextInputAction.send,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: _submit,
            scrollPadding: const EdgeInsets.all(Gaps.l),
            decoration: InputDecoration(
              labelText: 'Sua resposta em inglês',
              suffixIcon: IconButton(
                tooltip: 'Enviar resposta',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.send_rounded),
                onPressed: () => _submit(_input.text),
              ),
            ),
          ),
          if (_micAvailable == true)
            TextButton.icon(
              onPressed: _useMic,
              icon: const Icon(Icons.mic_rounded),
              label: const Text('Usar o microfone'),
            ),
        ] else ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(72),
            ),
            onPressed: _listening || _micAvailable != true ? null : _listen,
            icon: Icon(
              _listening ? Icons.hearing_rounded : Icons.mic_rounded,
              size: 32,
            ),
            label: Text(
              _listening ? 'Ouvindo...' : 'Toque para falar',
              textAlign: TextAlign.center,
            ),
          ),
          TextButton.icon(
            onPressed: _useKeyboard,
            icon: const Icon(Icons.keyboard_rounded),
            label: const Text('Digitar resposta'),
          ),
        ],
      ],
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.goal,
    required this.hint,
    required this.showHint,
    required this.onHint,
  });

  final String goal;
  final String hint;
  final bool showHint;
  final VoidCallback? onHint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gaps.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sua vez',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(goal, style: theme.textTheme.bodyLarge),
            if (showHint) ...[
              const SizedBox(height: Gaps.s),
              Text(
                'Dica: $hint',
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ] else if (onHint != null)
              TextButton.icon(
                onPressed: onHint,
                icon: const Icon(Icons.lightbulb_outline_rounded),
                label: const Text('Dica'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Quase certo: as palavras ditas aparecem; as que faltaram ficam ocultas.
class _CloseFeedback extends StatelessWidget {
  const _CloseFeedback({required this.grade});
  final SpeechGrade grade;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.titleMedium;
    final sentence = [
      for (final w in grade.words) w.ok ? w.text : 'palavra que faltou',
    ].join(' ');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Gaps.m),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: theme.colorScheme.error, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.edit_note_rounded, color: theme.colorScheme.error),
              const SizedBox(width: Gaps.s),
              Expanded(child: Text('Quase! Complete a frase:', style: style)),
            ],
          ),
          const SizedBox(height: Gaps.s),
          Semantics(
            label: sentence,
            excludeSemantics: true,
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final w in grade.words)
                  Text(
                    w.ok ? w.text : '___',
                    style: w.ok
                        ? style
                        : style?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w800,
                            decoration: TextDecoration.underline,
                          ),
                  ),
              ],
            ),
          ),
          if (grade.extras.isNotEmpty) ...[
            const SizedBox(height: Gaps.s),
            Text('Palavras a mais: ${grade.extras.join(', ')}'),
          ],
        ],
      ),
    );
  }
}

class _ModelAnswer extends StatelessWidget {
  const _ModelAnswer({required this.text, required this.onListen});
  final String text;
  final VoidCallback onListen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSecondaryContainer;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Gaps.m),
        decoration: BoxDecoration(
          color: theme.colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(AppTheme.radius),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Uma forma de dizer:', style: TextStyle(color: color)),
                  Text(
                    text,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Ouvir a resposta',
              color: color,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.volume_up_rounded),
              onPressed: onListen,
            ),
          ],
        ),
      ),
    );
  }
}
