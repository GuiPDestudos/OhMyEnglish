import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/core/theme/app_theme.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (name, theme) in [
    ('claro', AppTheme.light()),
    ('escuro', AppTheme.dark()),
  ]) {
    test('tema $name tem contraste AA', () {
      final s = theme.colorScheme;
      final pairs = {
        'primary': (s.primary, s.onPrimary),
        'secondary': (s.secondary, s.onSecondary),
        'primaryContainer': (s.primaryContainer, s.onPrimaryContainer),
        'secondaryContainer': (s.secondaryContainer, s.onSecondaryContainer),
        'surface': (s.surface, s.onSurface),
        'error': (s.error, s.onError),
      };
      for (final MapEntry(:key, :value) in pairs.entries) {
        expect(
          _contrast(value.$1, value.$2),
          greaterThanOrEqualTo(4.5),
          reason: key,
        );
      }
    });
  }
}
