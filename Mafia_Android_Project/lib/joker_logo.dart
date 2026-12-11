import 'package:flutter/material.dart';

class JokerLogo extends StatelessWidget {
  const JokerLogo({super.key, this.size = 190});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _JokerPainter()),
    );
  }
}

class _JokerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 200;
    canvas.save();
    canvas.scale(scale);

    final gold = const Color(0xFFFFC928);
    final lightGold = const Color(0xFFFFE36E);
    final black = const Color(0xFF050505);
    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(2, 2, 196, 196),
          const Radius.circular(30)),
      fill..color = black,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(3, 3, 194, 194),
          const Radius.circular(29)),
      stroke,
    );

    // Two simple, flowing jester points.
    final cap = Path()
      ..moveTo(48, 78)
      ..cubicTo(22, 42, 40, 25, 83, 55)
      ..cubicTo(91, 40, 100, 27, 100, 18)
      ..cubicTo(112, 31, 121, 43, 119, 57)
      ..cubicTo(160, 24, 180, 43, 151, 79);
    canvas.drawPath(cap, stroke..strokeWidth = 5);
    fill.color = gold;
    canvas.drawCircle(const Offset(35, 42), 7, fill);
    canvas.drawCircle(const Offset(165, 42), 7, fill);

    final face = Path()
      ..moveTo(48, 78)
      ..cubicTo(57, 70, 75, 68, 100, 72)
      ..cubicTo(125, 68, 143, 70, 152, 78)
      ..cubicTo(146, 119, 128, 151, 100, 169)
      ..cubicTo(72, 151, 54, 119, 48, 78)
      ..close();
    fill.shader = const LinearGradient(
      colors: [Color(0xFFFFE36E), Color(0xFFFFC928), Color(0xFFFFE36E)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ).createShader(const Rect.fromLTWH(48, 68, 104, 102));
    canvas.drawPath(face, fill);
    fill.shader = null;

    final eyes = Paint()..color = black;
    final leftEye = Path()
      ..moveTo(62, 94)
      ..quadraticBezierTo(78, 82, 91, 94)
      ..quadraticBezierTo(78, 111, 62, 94)
      ..close();
    final rightEye = Path()
      ..moveTo(109, 94)
      ..quadraticBezierTo(122, 82, 138, 94)
      ..quadraticBezierTo(122, 111, 109, 94)
      ..close();
    canvas.drawPath(leftEye, eyes);
    canvas.drawPath(rightEye, eyes);

    final smile = Path()
      ..moveTo(76, 124)
      ..quadraticBezierTo(100, 148, 124, 124);
    canvas.drawPath(smile, Paint()
      ..color = black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round);

    canvas.drawCircle(const Offset(100, 181), 4, Paint()..color = lightGold);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
