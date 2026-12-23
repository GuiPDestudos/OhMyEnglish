import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Logo textual + slogan, usado em login, cadastro e splash.
class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Semantics(
          label: 'OhMyEnglish',
          excludeSemantics: true,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(AppTheme.radius * 1.5),
            ),
            alignment: Alignment.center,
            child: const Text('💬', style: TextStyle(fontSize: 36)),
          ),
        ),
        const SizedBox(height: Gaps.m),
        Text(
          'OhMyEnglish',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: Gaps.s),
        Text(
          'Inglês de verdade, do jeito que se fala.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
      ],
    );
  }
}
