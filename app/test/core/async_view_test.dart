import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/widgets/async_view.dart';

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('loading mostra indicador', (tester) async {
    await tester.pumpWidget(wrap(AsyncView<int>(
      value: const AsyncLoading(),
      data: (v) => Text('$v'),
    )));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('erro mostra mensagem pt-BR e "Tentar de novo" chama onRetry',
      (tester) async {
    var retries = 0;
    await tester.pumpWidget(wrap(AsyncView<int>(
      value: const AsyncError(NetworkException(), StackTrace.empty),
      onRetry: () => retries++,
      data: (v) => Text('$v'),
    )));
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    await tester.tap(find.text('Tentar de novo'));
    expect(retries, 1);
  });

  testWidgets('erro sem onRetry não mostra botão', (tester) async {
    await tester.pumpWidget(wrap(AsyncView<int>(
      value: const AsyncError(FormatException('x'), StackTrace.empty),
      data: (v) => Text('$v'),
    )));
    expect(find.text('Tentar de novo'), findsNothing);
    expect(find.text('Algo deu errado. Tente de novo.'), findsOneWidget);
  });

  testWidgets('vazio mostra emptyText; com dados mostra o conteúdo',
      (tester) async {
    await tester.pumpWidget(wrap(AsyncView<List<int>>(
      value: const AsyncData([]),
      isEmpty: (l) => l.isEmpty,
      emptyText: 'Sem itens',
      data: (v) => Text('${v.length}'),
    )));
    expect(find.text('Sem itens'), findsOneWidget);
    await tester.pumpWidget(wrap(AsyncView<List<int>>(
      value: const AsyncData([1, 2]),
      isEmpty: (l) => l.isEmpty,
      data: (v) => Text('${v.length}'),
    )));
    expect(find.text('2'), findsOneWidget);
  });
}
