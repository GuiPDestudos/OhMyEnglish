import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ohmyenglish/core/widgets/brand_logo.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/storage/token_storage.dart';
import 'package:ohmyenglish/core/theme/app_theme.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/auth/domain/user.dart';
import 'package:ohmyenglish/features/auth/presentation/login_screen.dart';

import '../../helpers/fakes.dart';

Future<void> pumpLogin(WidgetTester tester, FakeAuthRepository repo) async {
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const Text('REGISTER')),
      GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      ],
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester, {String email = 'a@b.co', String pw = '12345678'}) async {
  await tester.enterText(find.widgetWithText(TextFormField, 'E-mail'), email);
  await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), pw);
}

void main() {
  testWidgets('campos vazios mostram erros e não chamam o repositório',
      (tester) async {
    final repo = FakeAuthRepository();
    await pumpLogin(tester, repo);
    await tester.tap(find.text('Entrar'));
    await tester.pump();
    expect(find.text('Informe seu e-mail.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsOneWidget);
    expect(repo.loginCalls, 0);
  });

  testWidgets('mostra logo e slogan', (tester) async {
    await pumpLogin(tester, FakeAuthRepository());
    expect(find.byType(BrandLogo), findsOneWidget);
    expect(find.text('Inglês de verdade, do jeito que se fala.'), findsOneWidget);
  });

  testWidgets('login ok navega para /home', (tester) async {
    final repo = FakeAuthRepository();
    await pumpLogin(tester, repo);
    await fill(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(repo.loginCalls, 1);
  });

  testWidgets('INVALID_CREDENTIALS mostra SnackBar em pt-BR', (tester) async {
    final repo = FakeAuthRepository()
      ..onLogin = (_, _) => throw const ServerException(
            code: 'INVALID_CREDENTIALS',
            message: 'Invalid',
            status: 401,
          );
    await pumpLogin(tester, repo);
    await fill(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('E-mail ou senha incorretos.'), findsOneWidget);
    expect(find.text('HOME'), findsNothing);
    // botão volta a ficar habilitado
    expect(find.text('Entrar'), findsOneWidget);
  });

  testWidgets('erro de rede mostra mensagem de conexão', (tester) async {
    final repo = FakeAuthRepository()
      ..onLogin = (_, _) => throw const NetworkException();
    await pumpLogin(tester, repo);
    await fill(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem conexão'), findsOneWidget);
  });

  testWidgets('duplo toque faz uma única chamada', (tester) async {
    final completer = Completer<User>();
    final repo = FakeAuthRepository()..onLogin = (_, _) => completer.future;
    await pumpLogin(tester, repo);
    await fill(tester);
    final button = find.byType(FilledButton).first;
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await tester.pump();
    expect(repo.loginCalls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    completer.complete(testUser);
    await tester.pumpAndSettle();
    expect(repo.loginCalls, 1);
  });

  testWidgets('mostrar/ocultar senha alterna a visibilidade', (tester) async {
    await pumpLogin(tester, FakeAuthRepository());
    EditableText field() => tester.widget<EditableText>(
          find.descendant(
            of: find.widgetWithText(TextFormField, 'Senha'),
            matching: find.byType(EditableText),
          ),
        );
    expect(field().obscureText, true);
    await tester.tap(find.byTooltip('Mostrar senha'));
    await tester.pump();
    expect(field().obscureText, false);
  });
}
