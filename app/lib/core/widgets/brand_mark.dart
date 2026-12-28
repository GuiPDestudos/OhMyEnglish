import 'package:flutter/material.dart';

/// Marca "O que fala": dois olhos sobre um balão em forma de boca aberta.
///
/// A geometria é a do logo original, em um viewBox `0 -70 200 280`.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    required this.ink,
    required this.mouth,
    this.width = 96,
  });

  final Color ink;
  final Color mouth;
  final double width;

  static const viewBox = Rect.fromLTWH(0, -70, 200, 280);

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, width * viewBox.height / viewBox.width),
      painter: BrandMarkPainter(ink: ink, mouth: mouth),
    );
  }
}

class BrandMarkPainter extends CustomPainter {
  const BrandMarkPainter({required this.ink, required this.mouth});

  final Color ink;
  final Color mouth;

  @override
  void paint(Canvas canvas, Size size) {
    const box = BrandMark.viewBox;
    canvas
      ..save()
      ..scale(size.width / box.width, size.height / box.height)
      ..translate(-box.left, -box.top);
    final inkPaint = Paint()..color = ink;
    for (final x in const [66.0, 134.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, -37), width: 32, height: 46),
        inkPaint,
      );
    }
    final tail = Path()
      ..moveTo(24, 150)
      ..cubicTo(28, 176, 20, 194, 6, 206)
      ..cubicTo(40, 209, 70, 200, 92, 188)
      ..close();
    canvas.drawPath(tail, inkPaint);
    // Contorno de 44 centrado no raio 74: vai do raio 52 ao 96.
    canvas
      ..drawCircle(const Offset(100, 96), 96, inkPaint)
      ..drawCircle(const Offset(100, 96), 52, Paint()..color = mouth)
      ..restore();
  }

  @override
  bool shouldRepaint(BrandMarkPainter oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.mouth != mouth;
}
