import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Faixa de feedback certo/errado (cor + ícone + texto, nunca só cor).
class FeedbackBanner extends StatelessWidget {
  const FeedbackBanner({super.key, required this.correct, required this.text});

  final bool correct;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = correct ? AppColors.success : AppColors.error;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Gaps.m),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppTheme.radius),
          border: Border.all(color: color, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
              color: color,
            ),
            const SizedBox(width: Gaps.s),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}
