import 'package:flutter/material.dart';

class CentaventoLogo extends StatelessWidget {
  const CentaventoLogo({this.size = 48, this.color, super.key});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: CentaventoMark(color ?? Theme.of(context).colorScheme.primary),
      );
}

/// Crescente, in the 100×100 coordinate space of assets/branding/centavento.svg.
/// A path keeps the lock screen and compact marks sharp from the first frame.
class CentaventoMark extends CustomPainter {
  const CentaventoMark(this.color);
  final Color color;

  static final _outline = Path()
    ..moveTo(48, 94)
    ..cubicTo(24, 92, 7, 74, 7, 50)
    ..cubicTo(7, 25, 27, 6, 52, 6)
    ..cubicTo(65, 6, 77, 11, 85, 20)
    ..lineTo(72, 34)
    ..cubicTo(67, 29, 60, 25, 52, 25)
    ..cubicTo(37, 25, 27, 36, 27, 50)
    ..cubicTo(27, 59, 31, 66, 38, 71)
    ..lineTo(38, 64)
    ..quadraticBezierTo(38, 62, 40, 62)
    ..lineTo(48, 62)
    ..close()
    ..moveTo(53, 94)
    ..lineTo(53, 54)
    ..quadraticBezierTo(53, 52, 55, 52)
    ..lineTo(65, 52)
    ..quadraticBezierTo(67, 52, 67, 54)
    ..lineTo(67, 91)
    ..cubicTo(62, 93, 58, 94, 53, 94)
    ..close()
    ..moveTo(72, 89)
    ..lineTo(72, 43)
    ..quadraticBezierTo(72, 41, 74, 41)
    ..lineTo(85, 41)
    ..quadraticBezierTo(87, 41, 87, 43)
    ..lineTo(87, 76)
    ..cubicTo(83, 81, 78, 86, 72, 89)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate((size.width - size.shortestSide) / 2,
        (size.height - size.shortestSide) / 2);
    canvas.scale(size.shortestSide / 100);
    canvas.drawPath(_outline, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(CentaventoMark oldDelegate) => oldDelegate.color != color;
}
