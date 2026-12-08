import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Application configuration loaded from `.env` via `flutter_dotenv`,
/// with fallback to environment declarations.
abstract final class AppConfig {
  static String get supabaseUrl =>
      dotenv.env['SUPABASE_URL'] ??
      const String.fromEnvironment(
        'SUPABASE_URL',
        defaultValue: 'https://rxlluffdibfoclobmsne.supabase.co',
      );

  static String get supabaseAnonKey =>
      dotenv.env['SUPABASE_ANON_KEY'] ??
      const String.fromEnvironment(
        'SUPABASE_ANON_KEY',
        defaultValue:
            'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJ4bGx1ZmZkaWJmb2Nsb2Jtc25lIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTQ0OTMwMTEsImV4cCI6MjExMDA2OTAxMX0.QDkfvgeOzy73NUa-JyJt8Wn0oYcCBRXO1hA0_wWzqnY',
      );

  /// Dev/demo switch: keep `false` to enforce real Supabase authentication and database.
  static const bool allowAnyLogin = false;

  /// Whether both required Supabase client settings were provided.
  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
