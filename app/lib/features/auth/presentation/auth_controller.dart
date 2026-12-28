import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../data/auth_repository.dart';
import '../domain/user.dart';

/// Estado de autenticação: `AsyncData(null)` = deslogado.
///
/// Login/cadastro NÃO passam por `AsyncLoading` (o router redirecionaria
/// para a splash no meio do envio); as telas controlam o próprio "enviando".
class AuthController extends AsyncNotifier<User?> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  Future<User?> build() async {
    ref.listen(sessionExpiredProvider, (_, _) {
      state = const AsyncData(null);
    });
    if (!await _repo.hasToken()) return null;
    try {
      return await _repo.me();
    } on UnauthorizedException {
      return null;
    }
  }

  Future<void> login(String email, String password) async {
    state = AsyncData(await _repo.login(email, password));
  }

  Future<void> register(String name, String email, String password) async {
    state = AsyncData(await _repo.register(name, email, password));
  }

  Future<void> selectTrack(String trackId) async {
    state = AsyncData(await _repo.selectTrack(trackId));
  }

  Future<void> setDailyGoal(int dailyGoal) async {
    state = AsyncData(await _repo.setDailyGoal(dailyGoal));
  }

  /// Recarrega o usuário (ex.: XP e sequência após uma aula).
  Future<void> refreshUser() async {
    try {
      state = AsyncData(await _repo.me());
    } on ApiException {
      // Mantém o usuário atual; o próximo pedido tratará 401.
    }
  }

  Future<void> logout() async {
    await _repo.logout();
    state = const AsyncData(null);
  }

  /// Tenta de novo após falha de rede na inicialização.
  void retry() => ref.invalidateSelf();
}

final authControllerProvider =
    AsyncNotifierProvider<AuthController, User?>(AuthController.new);
