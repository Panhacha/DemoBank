import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Persists Supabase Auth session tokens in [FlutterSecureStorage] instead of
/// plaintext SharedPreferences.
class SecureSupabaseLocalStorage extends LocalStorage {
  SecureSupabaseLocalStorage({
    SecureStorageService? storage,
    this.sessionKey = 'supabase_persist_session',
  }) : _storage = storage ?? FlutterSecureStorageService();

  final SecureStorageService _storage;
  final String sessionKey;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    final value = await _storage.read(sessionKey);
    return value != null && value.isNotEmpty;
  }

  @override
  Future<String?> accessToken() {
    return _storage.read(sessionKey);
  }

  @override
  Future<void> persistSession(String persistSessionString) {
    return _storage.write(sessionKey, persistSessionString);
  }

  @override
  Future<void> removePersistedSession() {
    return _storage.delete(sessionKey);
  }
}

