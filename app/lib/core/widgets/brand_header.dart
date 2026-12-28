import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'brand_logo.dart';

/// Logo principal + slogan, usado em login, cadastro e splash.
class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: Gaps.l,
              vertical: Gaps.l,
            ),
            decoration: BoxDecoration(
              color: dark ? AppColors.ink : AppColors.lilac,
              borderRadius: BorderRadius.circular(AppTheme.radius * 1.5),
            ),
            child: BrandLogo(ink: dark ? AppColors.lilac : AppColors.ink),
          ),
        ),
        const SizedBox(height: Gaps.m),
        Text(
          'Inglês de verdade, do jeito que se fala.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
      ],
    );
  }
}
