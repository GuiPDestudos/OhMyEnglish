import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/core/network/api_client.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/router/app_router.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/auth/domain/user.dart';
import 'package:ohmyenglish/features/auth/presentation/auth_controller.dart';

import '../../helpers/fakes.dart';

ProviderContainer containerWith(FakeAuthRepository repo) {
  final c = ProviderContainer(
    retry: noAutoRetry,
    overrides: [authRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('sem token → usuário nulo (sem chamar /me)', () async {
    final repo = FakeAuthRepository(hasTokenValue: false)
      ..onMe = () => throw StateError('não deveria chamar');
    final c = containerWith(repo);
    expect(await c.read(authControllerProvider.future), isNull);
  });

  test('com token → carrega o usuário', () async {
    final c = containerWith(FakeAuthRepository(hasTokenValue: true));
    expect((await c.read(authControllerProvider.future))?.name, 'Ana Souza');
  });

  test('401 em /me → nulo, sem erro', () async {
    final repo = FakeAuthRepository(hasTokenValue: true)
      ..onMe = () => throw const UnauthorizedException();
    final c = containerWith(repo);
    expect(await c.read(authControllerProvider.future), isNull);
  });

  test('falha de rede em /me → AsyncError (splash com retry)', () async {
    final repo = FakeAuthRepository(hasTokenValue: true)
      ..onMe = () => throw const NetworkException();
    final c = containerWith(repo);
    await expectLater(
      c.read(authControllerProvider.future),
      throwsA(isA<NetworkException>()),
    );
    expect(c.read(authControllerProvider).hasError, true);
  });

  test('sessão expirada durante o uso leva a usuário nulo', () async {
    final c = containerWith(FakeAuthRepository(hasTokenValue: true));
    await c.read(authControllerProvider.future);
    c.read(sessionExpiredProvider.notifier).notify();
    expect(c.read(authControllerProvider).value, isNull);
  });

  test('logout limpa o usuário', () async {
    final repo = FakeAuthRepository(hasTokenValue: true);
    final c = containerWith(repo);
    await c.read(authControllerProvider.future);
    await c.read(authControllerProvider.notifier).logout();
    expect(c.read(authControllerProvider).value, isNull);
    expect(repo.logoutCalls, 1);
  });

  group('authRedirect', () {
    const noTrack = User(
      id: 1,
      name: 'A',
      email: 'a@b.co',
      xp: 0,
      streak: 0,
      selectedTrackId: null,
    );
    test('carregando ou erro → splash', () {
      expect(authRedirect(const AsyncLoading(), '/home'), Routes.splash);
      expect(
        authRedirect(const AsyncError<User?>(NetworkException(), StackTrace.empty), '/home'),
        Routes.splash,
      );
      expect(authRedirect(const AsyncLoading(), Routes.splash), isNull);
    });
    test('sem usuário → login (mas permite register)', () {
      expect(authRedirect(const AsyncData(null), '/home'), Routes.login);
      expect(authRedirect(const AsyncData(null), '/lessons/x'), Routes.login);
      expect(authRedirect(const AsyncData(null), Routes.register), isNull);
      expect(authRedirect(const AsyncData(null), Routes.login), isNull);
    });
    test('sem trilha → onboarding', () {
      expect(authRedirect(const AsyncData(noTrack), '/home'), Routes.onboarding);
      expect(authRedirect(const AsyncData(noTrack), Routes.onboarding), isNull);
    });
    test('logado com trilha: sai de login/splash, resto livre', () {
      expect(authRedirect(const AsyncData(testUser), Routes.login), Routes.home);
      expect(authRedirect(const AsyncData(testUser), Routes.splash), Routes.home);
      expect(authRedirect(const AsyncData(testUser), '/lessons/x'), isNull);
    });
  });
}
