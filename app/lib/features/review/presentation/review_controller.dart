import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_controller.dart';
import '../../tracks/data/tracks_repository.dart';
import '../data/review_repository.dart';
import '../domain/review.dart';

final reviewItemsProvider = FutureProvider.autoDispose<List<ReviewItem>>(
  (ref) => ref.watch(reviewRepositoryProvider).items(),
);

/// Envio da revisão: `AsyncData(null)` = ainda não enviada.
class ReviewSubmit extends Notifier<AsyncValue<ReviewResult?>> {
  @override
  AsyncValue<ReviewResult?> build() => const AsyncData(null);

  /// Envia (ou reenvia) as respostas. Seguro contra toque duplo.
  Future<void> submit(List<ReviewAnswer> answers) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    try {
      final result = await ref.read(reviewRepositoryProvider).submit(
            answers,
            DateTime.now().timeZoneOffset.inMinutes,
          );
      if (!ref.mounted) return;
      state = AsyncData(result);
      ref.invalidate(progressProvider);
      await ref.read(authControllerProvider.notifier).refreshUser();
    } catch (e, st) {
      if (!ref.mounted) return;
      state = AsyncError(e, st);
    }
  }
}

final reviewSubmitProvider =
    NotifierProvider.autoDispose<ReviewSubmit, AsyncValue<ReviewResult?>>(
  ReviewSubmit.new,
);
