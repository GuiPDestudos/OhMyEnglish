import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'brand_mark.dart';

/// Logo principal: a marca no lugar do "O" seguida de "hMyEnglish".
///
/// É um desenho, não texto de interface: ignora o `textScaler`, encolhe para
/// caber na largura e é lido como um único "OhMyEnglish".
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, required this.ink, this.mouth = AppColors.coral});

  final Color ink;
  final Color mouth;

  @override
  Widget build(BuildContext context) {
    final painter = _LogoPainter(ink: ink, mouth: mouth);
    return Semantics(
      label: 'OhMyEnglish',
      image: true,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: CustomPaint(size: painter.measure(), painter: painter),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter({required this.ink, required this.mouth});

  final Color ink;
  final Color mouth;

  // Medidas do original, com o texto em 184px.
  static const _fontSize = 184.0;
  static const _markSize = Size(156, 218.4);
  static const _markDrop = 14.0; // quanto a marca desce além da linha de base
  static const _gap = 8.0;

  TextPainter _text() => TextPainter(
    text: TextSpan(
      text: 'hMyEnglish',
      style: TextStyle(
        fontFamily: AppTheme.brandFont,
        fontSize: _fontSize,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.015 * _fontSize,
        height: 1,
        color: ink,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  /// Posição da linha de base a partir do topo do desenho.
  double _baseline(TextPainter text) => math.max(
    _markSize.height - _markDrop,
    text.computeDistanceToActualBaseline(TextBaseline.alphabetic),
  );

  Size measure() {
    final text = _text();
    final baseline = _baseline(text);
    final descent =
        text.height -
        text.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final size = Size(
      _markSize.width + _gap + text.width,
      baseline + math.max(_markDrop, descent),
    );
    text.dispose();
    return size;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final text = _text();
    final baseline = _baseline(text);
    text.paint(
      canvas,
      Offset(
        _markSize.width + _gap,
        baseline -
            text.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
    text.dispose();
    canvas
      ..save()
      ..translate(0, baseline + _markDrop - _markSize.height);
    BrandMarkPainter(ink: ink, mouth: mouth).paint(canvas, _markSize);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.mouth != mouth;
}
