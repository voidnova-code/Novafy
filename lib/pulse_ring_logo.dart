import 'dart:math' as math;

import 'package:flutter/widgets.dart';

class PulseRingLogo extends StatelessWidget {
  const PulseRingLogo({
    super.key,
    this.size = 72,
    this.lightBackground = false,
  });

  final double size;
  final bool lightBackground;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _PulseRingPainter(lightBackground: lightBackground),
    );
  }
}

class _PulseRingPainter extends CustomPainter {
  const _PulseRingPainter({required this.lightBackground});

  final bool lightBackground;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 240;
    canvas.scale(scale);

    final background = Paint()
      ..color = lightBackground
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF0A0A0A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 240, 240),
        const Radius.circular(54),
      ),
      background,
    );

    final ring = Paint()
      ..color = lightBackground
          ? const Color(0xFF15803D)
          : const Color(0xFF22C55E)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (var i = 0; i < 20; i++) {
      final angle = i * math.pi / 10;
      final start = Offset(
        120 + 70 * math.cos(angle),
        120 + 70 * math.sin(angle),
      );
      final end = Offset(
        120 + 100 * math.cos(angle),
        120 + 100 * math.sin(angle),
      );
      canvas.drawLine(start, end, ring);
    }

    canvas.drawCircle(
      const Offset(120, 120),
      56,
      Paint()
        ..color = lightBackground
            ? const Color(0xFFFFFFFF)
            : const Color(0xFF0A0A0A)
        ..style = PaintingStyle.fill,
    );

    final play = Path()
      ..moveTo(108, 96)
      ..lineTo(108, 144)
      ..lineTo(148, 120)
      ..close();
    canvas.drawPath(
      play,
      Paint()
        ..color = lightBackground
            ? const Color(0xFF000000)
            : const Color(0xFFFFFFFF)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _PulseRingPainter oldDelegate) {
    return oldDelegate.lightBackground != lightBackground;
  }
}
