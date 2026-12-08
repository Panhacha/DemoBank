// lib/core/theme/app_colors.dart
import 'package:flutter/material.dart';
import 'app_theme.dart';

abstract final class AppColors {
  static const Color primary = Color(0xFF10B981); // Emerald accent
  static const Color primaryLight = Color(0xFF34D399);
  static const Color background = AppTheme.oledBlack;
  static const Color backgroundSecondary = Color(0xFF1E2024);
  static const Color surface = AppTheme.glassSurface;
  static const Color surfaceElevated = AppTheme.glassSurfaceElevated;
  static const Color textPrimary = AppTheme.pureWhite;
  static const Color textSecondary = AppTheme.mutedSilver;
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);

  // Khmer Banking Accent Palette
  static const Color khqrRed = Color(0xFFE11D48); // Bakong / KHQR Crimson Red
  static const Color cambodiaBlue = Color(0xFF1E3A8A); // Royal Blue
  static const Color royalGold = Color(0xFFF59E0B); // Gold / Rewards
}

