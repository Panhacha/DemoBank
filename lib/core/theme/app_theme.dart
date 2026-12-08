import 'package:flutter/material.dart';

/// Application Material 3 theme definitions.
///
/// Implements the "Blur Black, White, Blur" aesthetic:
/// - Pitch OLED black backgrounds (`0xFF000000`)
/// - Frosted dark glass containers with subtle specular borders (8-12% white)
/// - High-contrast pure white primary capsule/pill buttons with black text
/// - Crisp typography in pure white with muted cool silver secondary text
abstract final class AppTheme {
  // Brand monochrome palette
  static const Color oledBlack = Color(0xFF000000);
  static const Color glassSurface = Color(0xFF141518);
  static const Color glassSurfaceElevated = Color(0xFF1B1C22);
  static const Color glassBorder = Color(0x1AFFFFFF); // 10% white
  static const Color glassBorderStrong = Color(0x33FFFFFF); // 20% white
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color mutedSilver = Color(0xFF8E8E93);
  static const Color darkSilver = Color(0xFF636366);

  static ThemeData get dark {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: pureWhite,
      onPrimary: oledBlack,
      primaryContainer: Color(0xFF22242B),
      onPrimaryContainer: pureWhite,
      secondary: Color(0xFFE5E7EB),
      onSecondary: oledBlack,
      secondaryContainer: Color(0xFF1E2026),
      onSecondaryContainer: pureWhite,
      tertiary: mutedSilver,
      onTertiary: oledBlack,
      error: Color(0xFFEF4444),
      onError: pureWhite,
      errorContainer: Color(0xFF381517),
      onErrorContainer: Color(0xFFFCA5A5),
      surface: oledBlack,
      onSurface: pureWhite,
      onSurfaceVariant: mutedSilver,
      outline: Color(0xFF3A3D46),
      outlineVariant: glassBorder,
      surfaceContainerHighest: glassSurfaceElevated,
      surfaceContainerHigh: Color(0xFF17181D),
      surfaceContainer: glassSurface,
      surfaceContainerLow: Color(0xFF0D0E11),
      surfaceContainerLowest: oledBlack,
      shadow: Colors.black,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: oledBlack,
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: pureWhite,
        iconTheme: IconThemeData(color: pureWhite),
      ),
      cardTheme: CardThemeData(
        color: glassSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: glassBorder, width: 1.0),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: glassSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        hintStyle: const TextStyle(color: darkSilver),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: glassBorder),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: pureWhite, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: pureWhite,
          foregroundColor: oledBlack,
          minimumSize: const Size(64, 52),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: pureWhite,
          minimumSize: const Size(64, 52),
          side: const BorderSide(color: glassBorderStrong),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: pureWhite,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: glassSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          side: BorderSide(color: glassBorder, width: 1.0),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: glassSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: glassBorder),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return pureWhite;
            return glassSurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return oledBlack;
            return mutedSilver;
          }),
          side: WidgetStateProperty.all(const BorderSide(color: glassBorder)),
          shape: WidgetStateProperty.all(const StadiumBorder()),
        ),
      ),
    );
  }

  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: pureWhite,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFFF7F8FA),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x14000000)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: oledBlack,
          foregroundColor: pureWhite,
          minimumSize: const Size(64, 52),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
