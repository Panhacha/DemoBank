import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Paints the deep indigo-violet & magenta wave background matching the
/// brand backdrop (`#030108` velvet dark base with royal indigo wave and
/// top/bottom violet-magenta blooms).
class AppWaveBackground extends StatelessWidget {
  const AppWaveBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _WaveBackgroundPainter(),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _WaveBackgroundPainter extends CustomPainter {
  const _WaveBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;

    // 1. Deep velvet obsidian-violet base gradient
    final basePaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(w, h),
        const [
          Color(0xFF070212),
          Color(0xFF0A0418),
          Color(0xFF020105),
        ],
        const [0.0, 0.5, 1.0],
      );
    canvas.drawRect(rect, basePaint);

    // 2. Top soft plum-violet glow (slightly left of center)
    final topGlowPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(w * 0.34, h * 0.14),
        w * 0.72,
        const [
          Color(0xC75B2194),
          Color(0x612E1054),
          Color(0x00030108),
        ],
        const [0.0, 0.55, 1.0],
      );
    canvas.drawRect(rect, topGlowPaint);

    // 3. Sweeping royal-indigo bezier wave
    final wavePath = Path()
      ..moveTo(-w * 0.05, h * 0.25)
      ..cubicTo(
        w * 0.22,
        h * 0.30,
        w * 0.36,
        h * 0.56,
        w * 0.58,
        h * 0.49,
      )
      ..cubicTo(
        w * 0.78,
        h * 0.43,
        w * 0.90,
        h * 0.49,
        w * 1.05,
        h * 0.57,
      )
      ..lineTo(w * 1.05, h * 1.08)
      ..lineTo(-w * 0.05, h * 1.08)
      ..close();

    final waveShader = ui.Gradient.linear(
      Offset(0, h * 0.25),
      Offset(w, h * 0.95),
      const [
        Color(0xE04538C8),
        Color(0xDB2E2386),
        Color(0xD01B1557),
      ],
      const [0.0, 0.5, 1.0],
    );

    // Soft feathered outer edge for creamy gradient transition
    final softWavePaint = Paint()
      ..shader = waveShader
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26);
    canvas.drawPath(wavePath, softWavePaint);

    final coreWavePaint = Paint()..shader = waveShader;
    canvas.drawPath(wavePath, coreWavePaint);

    // 4. Deep velvet shadow across lower center
    final botCenterPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(w * 0.50, h * 0.95),
        w * 0.65,
        const [
          Color(0xF204020A),
          Color(0xA6070312),
          Color(0x00070312),
        ],
        const [0.0, 0.6, 1.0],
      );
    canvas.drawRect(rect, botCenterPaint);

    // 5. Bottom-left magenta-violet bloom
    final botLeftPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(w * 0.10, h * 0.96),
        w * 0.70,
        const [
          Color(0xE08824BD),
          Color(0x6B461472),
          Color(0x0004010A),
        ],
        const [0.0, 0.52, 1.0],
      );
    canvas.drawRect(rect, botLeftPaint);

    // 6. Bottom-right deep plum bloom
    final botRightPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(w * 0.94, h * 0.94),
        w * 0.62,
        const [
          Color(0xD1741FA3),
          Color(0x59320D52),
          Color(0x00020105),
        ],
        const [0.0, 0.55, 1.0],
      );
    canvas.drawRect(rect, botRightPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

