import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/core/theme/app_theme.dart';
import 'package:ohmyenglish/core/widgets/brand_header.dart';
import 'package:ohmyenglish/core/widgets/brand_logo.dart';

void main() {
  testWidgets('BrandLogo cabe em 200 de largura com fonte 2x', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Center(
            child: SizedBox(width: 200, child: BrandLogo(ink: AppColors.ink)),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final size = tester.getSize(find.byType(BrandLogo));
    expect(size.width, 200);
    expect(size.height, lessThan(100));
    expect(find.bySemanticsLabel('OhMyEnglish'), findsOneWidget);
    semantics.dispose();
  });

  for (final (name, theme, panel) in [
    ('claro', AppTheme.light(), AppColors.lilac),
    ('escuro', AppTheme.dark(), AppColors.ink),
  ]) {
    testWidgets('BrandHeader no tema $name', (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(body: BrandHeader()),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('OhMyEnglish'), findsOneWidget);
      expect(
        find.text('Inglês de verdade, do jeito que se fala.'),
        findsOneWidget,
      );
      final box = tester.widget<Container>(
        find.ancestor(
          of: find.byType(BrandLogo),
          matching: find.byType(Container),
        ),
      );
      expect((box.decoration! as BoxDecoration).color, panel);
      semantics.dispose();
    });
  }
}
