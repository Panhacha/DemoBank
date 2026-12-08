import 'dart:ui';
import 'package:flutter/material.dart';

/// Reusable glassmorphic frosted card with optional top-right radial blur sheen.
///
/// Implements the "Blur Black, White, Blur" aesthetic:
/// - Pitch black & dark charcoal translucent surfaces
/// - Specular subtle 8-12% white highlight border
/// - BackdropFilter gaussian blur
/// - Subtle radial sheen highlight in the top-right corner
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 22.0,
    this.sigma = 16.0,
    this.color,
    this.borderColor,
    this.borderWidth = 1.0,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.hasSheen = false,
  });

  final Widget child;
  final double borderRadius;
  final double sigma;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final bool hasSheen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bg = color ??
        (isDark
            ? const Color(0xFF141518).withValues(alpha: 0.82)
            : Colors.white.withValues(alpha: 0.88));

    final border = borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.09)
            : Colors.black.withValues(alpha: 0.07));

    Widget content = Container(
      width: width,
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: border, width: borderWidth),
        gradient: hasSheen && isDark
            ? RadialGradient(
                center: const Alignment(0.85, -0.85),
                radius: 1.15,
                colors: [
                  Colors.white.withValues(alpha: 0.12),
                  Colors.transparent,
                ],
              )
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );

    if (margin != null) {
      content = Padding(padding: margin!, child: content);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: content,
      ),
    );
  }
}

