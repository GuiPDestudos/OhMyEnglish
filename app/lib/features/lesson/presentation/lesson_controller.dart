import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_controller.dart';
import '../../tracks/data/tracks_repository.dart';
import '../data/lesson_repository.dart';
import '../domain/lesson.dart';
import '../domain/lesson_session.dart';

/// Sessão da aula em andamento (`autoDispose`: sair da tela descarta tudo).
class LessonController extends AsyncNotifier<LessonSession> {
  LessonController(this.lessonId);

  final String lessonId;

  @override
  Future<LessonSession> build() async {
    final lesson = await ref.read(lessonRepositoryProvider).lesson(lessonId);
    return LessonSession.start(lesson);
  }

  LessonSession? get _session => state.value;

  void nextCard() {
    final s = _session;
    if (s == null || s.phase != LessonPhase.learn) return;
    state = AsyncData(s.nextCard());
  }

  void chooseOption(String choiceId) {
    final s = _session;
    if (s == null || s.phase != LessonPhase.dialogue) return;
    state = AsyncData(s.chooseOption(choiceId));
  }

  void attemptTurn(String heard) {
    final s = _session;
    if (s == null || s.phase != LessonPhase.conversation) return;
    state = AsyncData(s.attemptTurn(heard));
  }

  void nextTurn() {
    final s = _session;
    if (s == null ||
        s.phase != LessonPhase.conversation ||
        !s.turnResolved) {
      return;
    }
    state = AsyncData(s.nextTurn());
  }

  /// Registra a resposta. Ao terminar, a `ResultView` dispara o envio (o
  /// provider autoDispose do envio só vive enquanto alguém o observa).
  void answerQuiz(String value) {
    final s = _session;
    if (s == null || s.phase != LessonPhase.quiz) return;
    state = AsyncData(s.answerQuiz(value));
  }
}

final lessonControllerProvider = AsyncNotifierProvider.autoDispose
    .family<LessonController, LessonSession, String>(LessonController.new);

/// Estado do envio do resultado: `AsyncData(null)` = ainda não enviado.
class LessonSubmit extends Notifier<AsyncValue<LessonResult?>> {
  LessonSubmit(this.lessonId);

  final String lessonId;

  @override
  AsyncValue<LessonResult?> build() => const AsyncData(null);

  /// Envia (ou reenvia) as respostas da sessão. Seguro contra toque duplo.
  Future<void> submit() async {
    if (state.isLoading) return;
    final session = ref.read(lessonControllerProvider(lessonId)).value;
    if (session == null || session.phase != LessonPhase.finished) return;
    final trackId = session.lesson.trackId;
    state = const AsyncLoading();
    try {
      final result = await ref.read(lessonRepositoryProvider).complete(
            lessonId,
            session.answers,
            DateTime.now().timeZoneOffset.inMinutes,
          );
      if (!ref.mounted) return;
      state = AsyncData(result);
      ref.invalidate(progressProvider);
      ref.invalidate(trackDetailProvider(trackId));
      await ref.read(authControllerProvider.notifier).refreshUser();
    } catch (e, st) {
      if (!ref.mounted) return;
      state = AsyncError(e, st);
    }
  }
}

final lessonSubmitProvider = NotifierProvider.autoDispose
    .family<LessonSubmit, AsyncValue<LessonResult?>, String>(LessonSubmit.new);
