import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Represents the startup initialization outcome of the Supabase client.
sealed class SupabaseInitState {
  const SupabaseInitState();
}

final class SupabaseInitNotConfigured extends SupabaseInitState {
  const SupabaseInitNotConfigured();
}

final class SupabaseInitReady extends SupabaseInitState {
  const SupabaseInitReady();
}

final class SupabaseInitFailed extends SupabaseInitState {
  const SupabaseInitFailed(this.message);

  final String message;
}

/// Overridden in `main()` after attempting `Supabase.initialize`.
final supabaseInitStateProvider = Provider<SupabaseInitState>((ref) {
  return const SupabaseInitNotConfigured();
});

