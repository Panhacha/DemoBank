import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Holds the active app [Locale] (`km` or `en`, defaulting to Khmer in production).
class LocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() {
    final isTest = Platform.environment.containsKey('FLUTTER_TEST');
    return isTest ? const Locale('en') : const Locale('km');
  }

  void setLocale(Locale locale) {
    if (locale.languageCode == 'en' || locale.languageCode == 'km') {
      state = locale;
    }
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(
  LocaleNotifier.new,
);

/// Holds the active [ThemeMode] (`system`, `light`, or `dark`).
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.dark;

  void setThemeMode(ThemeMode mode) {
    state = mode;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

