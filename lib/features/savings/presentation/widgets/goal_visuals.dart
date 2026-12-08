import 'dart:math' as math;

import 'package:demo_bank_app/features/savings/domain/goal_projection_calculator.dart';
import 'package:flutter/material.dart';

class GoalIconOption {
  const GoalIconOption({
    required this.key,
    required this.icon,
    required this.labelKm,
    required this.labelEn,
  });

  final String key;
  final IconData icon;
  final String labelKm;
  final String labelEn;
}

abstract final class GoalVisuals {
  static const List<GoalIconOption> iconOptions = [
    GoalIconOption(
      key: 'savings',
      icon: Icons.savings_outlined,
      labelKm: 'សន្សំ',
      labelEn: 'Savings',
    ),
    GoalIconOption(
      key: 'emergency',
      icon: Icons.shield_outlined,
      labelKm: 'បន្ទាន់',
      labelEn: 'Emergency',
    ),
    GoalIconOption(
      key: 'home',
      icon: Icons.home_outlined,
      labelKm: 'ផ្ទះ',
      labelEn: 'Home',
    ),
    GoalIconOption(
      key: 'flight',
      icon: Icons.flight_takeoff_rounded,
      labelKm: 'ដំណើរកម្សាន្ត',
      labelEn: 'Travel',
    ),
    GoalIconOption(
      key: 'school',
      icon: Icons.school_outlined,
      labelKm: 'ការសិក្សា',
      labelEn: 'Education',
    ),
    GoalIconOption(
      key: 'car',
      icon: Icons.directions_car_outlined,
      labelKm: 'រថយន្ត',
      labelEn: 'Vehicle',
    ),
    GoalIconOption(
      key: 'phone',
      icon: Icons.smartphone_outlined,
      labelKm: 'ទូរស័ព្ទ',
      labelEn: 'Phone',
    ),
    GoalIconOption(
      key: 'laptop',
      icon: Icons.laptop_mac_rounded,
      labelKm: 'កុំព្យូទ័រ',
      labelEn: 'Tech',
    ),
    GoalIconOption(
      key: 'health',
      icon: Icons.favorite_border_rounded,
      labelKm: 'សុខភាព',
      labelEn: 'Health',
    ),
    GoalIconOption(
      key: 'wedding',
      icon: Icons.celebration_outlined,
      labelKm: 'អាពាហ៍ពិពាហ៍',
      labelEn: 'Event',
    ),
    GoalIconOption(
      key: 'business',
      icon: Icons.storefront_outlined,
      labelKm: 'អាជីវកម្ម',
      labelEn: 'Business',
    ),
    GoalIconOption(
      key: 'gift',
      icon: Icons.card_giftcard_rounded,
      labelKm: 'អំណោយ',
      labelEn: 'Gift',
    ),
  ];

  static const List<String> colorHexOptions = [
    '#10B981', // Emerald
    '#3B82F6', // Blue
    '#8B5CF6', // Violet
    '#0EA5E9', // Sky Blue
    '#EC4899', // Pink
    '#14B8A6', // Teal
    '#EF4444', // Coral Red
    '#E5E7EB', // Monochrome Silver
  ];

  static IconData iconForKey(String key) {
    for (final opt in iconOptions) {
      if (opt.key == key) return opt.icon;
    }
    return Icons.savings_outlined;
  }

  static Color colorFromHex(String hex) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      if (value != null) return Color(value);
    }
    return const Color(0xFF10B981);
  }

  static Color paceColor(GoalPaceStatus status) {
    return switch (status) {
      GoalPaceStatus.completed => const Color(0xFF10B981),
      GoalPaceStatus.onTrack => const Color(0xFF10B981),
      GoalPaceStatus.behind => const Color(0xFF38BDF8),
      GoalPaceStatus.overdue => const Color(0xFFEF4444),
      GoalPaceStatus.noDeadline => const Color(0xFF94A3B8),
    };
  }
}

/// Compact circular progress ring for goal cards and detail header.
class GoalProgressRing extends StatelessWidget {
  const GoalProgressRing({
    super.key,
    required this.progress,
    required this.color,
    required this.size,
    this.strokeWidth = 5,
    this.child,
  });

  final double progress;
  final Color color;
  final double size;
  final double strokeWidth;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _RingPainter(
              progress: progress.clamp(0.0, 1.0),
              color: color,
              trackColor: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.black.withValues(alpha: 0.08),
              strokeWidth: strokeWidth,
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;
    final sweepPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      sweepPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor;
}

/// Lightweight built-in confetti burst overlay played when a goal completes.
class GoalConfettiOverlay extends StatefulWidget {
  const GoalConfettiOverlay({super.key});

  @override
  State<GoalConfettiOverlay> createState() => _GoalConfettiOverlayState();
}

class _GoalConfettiOverlayState extends State<GoalConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_ConfettiPiece> _pieces;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(42);
    const palette = [
      Color(0xFF10B981),
      Color(0xFFF59E0B),
      Color(0xFF3B82F6),
      Color(0xFFEC4899),
      Color(0xFFFFFFFF),
      Color(0xFF8B5CF6),
    ];
    _pieces = List.generate(42, (i) {
      return _ConfettiPiece(
        x: rng.nextDouble(),
        speed: 0.45 + rng.nextDouble() * 0.65,
        drift: (rng.nextDouble() - 0.5) * 0.28,
        size: 5 + rng.nextDouble() * 6,
        rotation: rng.nextDouble() * math.pi * 2,
        color: palette[i % palette.length],
      );
    });
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (_controller.isCompleted) return const SizedBox.shrink();
          return CustomPaint(
            size: Size.infinite,
            painter: _ConfettiPainter(
              progress: _controller.value,
              pieces: _pieces,
            ),
          );
        },
      ),
    );
  }
}

class _ConfettiPiece {
  const _ConfettiPiece({
    required this.x,
    required this.speed,
    required this.drift,
    required this.size,
    required this.rotation,
    required this.color,
  });

  final double x;
  final double speed;
  final double drift;
  final double size;
  final double rotation;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.progress, required this.pieces});

  final double progress;
  final List<_ConfettiPiece> pieces;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = (1.0 - ((progress - 0.65).clamp(0.0, 0.35) / 0.35)).clamp(0.0, 1.0);
    for (final p in pieces) {
      final dx = (p.x + p.drift * progress) * size.width;
      final dy = (-0.08 + progress * p.speed * 1.15) * size.height;
      final paint = Paint()..color = p.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(p.rotation + progress * 6);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.55),
          const Radius.circular(1.5),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
