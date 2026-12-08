import 'package:flutter/material.dart';

/// Design tokens from `BankingAppFullSpec` (`version: 2.0.0`,
/// `themeName: EyeFriendlyMonoRed`).
abstract final class MonoRedTokens {
  static const Color background = Color(0xFF121212);
  static const Color surface = Color(0xFF1C1C1E);
  static const Color surfaceElevated = Color(0xFF262629);
  static const Color border = Color(0xFF2F2F33);

  static const Color textPrimary = Color(0xFFF2F2F2);
  static const Color textSecondary = Color(0xFFA1A1A6);
  static const Color textMuted = Color(0xFF71717A);

  static const Color accentRed = Color(0xFFE5484D);
  static const Color accentRedHover = Color(0xFFD43B40);
  static const Color accentRedSoft = Color(0x29E5484D); // rgba(229, 72, 77, 0.16)

  static const Color accentWhite = Color(0xFFF2F2F2);
  static const Color onAccentWhite = Color(0xFF121212);
  static const Color onAccentRed = Color(0xFFFFFFFF);

  static const Color incomeBar = Color(0xFFE5E5E7);
  static const Color expenseBar = Color(0xFFE5484D);
  static const Color scannerBackdrop = Color(0xB8121212); // rgba(18, 18, 18, 0.72)

  // Spacing & Radius
  static const double screenPadding = 16;
  static const double cardPadding = 14;
  static const double sectionGap = 16;
  static const double itemGap = 10;

  static const double cardRadius = 16;
  static const double inputRadius = 12;
  static const double buttonRadius = 12;
  static const double pillRadius = 999;

  // Typography Scale
  static const double titleSize = 18;
  static const double heroAmountSize = 28;
  static const double cardAmountSize = 16;
  static const double compactAmountSize = 13;
  static const double bodySize = 14;
  static const double captionSize = 12;

  static const List<FontFeature> tabularNums = [FontFeature.tabularFigures()];
}

