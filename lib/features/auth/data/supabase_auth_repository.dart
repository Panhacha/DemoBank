import 'dart:async';
import 'dart:io';

import 'package:demo_bank_app/features/auth/domain/auth_failure.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed implementation of [AuthRepository].
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<String?> authUserIdStream() {
    return _client.auth.onAuthStateChange.map(
      (event) => event.session?.user.id ?? _client.auth.currentUser?.id,
    );
  }

  @override
  String? currentUserId() => _client.auth.currentUser?.id;

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final identifier = email.trim();
    final effectiveEmail = identifier.contains('@')
        ? identifier
        : '${identifier.replaceAll(RegExp(r'\s+'), '')}@phone.demobank.com';

    try {
      await _client.auth.signInWithPassword(
        email: effectiveEmail,
        password: password,
      );
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    final identifier = email.trim();
    final isPhone = !identifier.contains('@');
    final effectiveEmail = isPhone
        ? '${identifier.replaceAll(RegExp(r'\s+'), '')}@phone.demobank.com'
        : identifier;
    final effectivePhone = (phone != null && phone.trim().isNotEmpty)
        ? phone.trim()
        : (isPhone ? identifier : null);

    try {
      final response = await _client.auth.signUp(
        email: effectiveEmail,
        password: password,
        data: {
          'full_name': fullName.trim(),
          if (effectivePhone != null && effectivePhone.isNotEmpty)
            'phone': effectivePhone,
        },
      );
      return SignUpResult(
        requiresEmailConfirmation: response.session == null,
      );
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<UserProfile?> fetchProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;

    try {
      final row = await _client
          .from('profile_summary')
          .select('id, full_name, phone, language, has_pin, created_at')
          .eq('id', user.id)
          .maybeSingle();

      if (row == null) return null;
      return UserProfile.fromMap(row, email: user.email);
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> updateProfile({
    required String fullName,
    String? language,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthFailure(
        AuthFailureCode.invalidCredentials,
        'User not authenticated',
      );
    }
    try {
      final payload = <String, dynamic>{
        'full_name': fullName.trim(),
      };
      if (language != null) {
        payload['language'] = language;
      }
      await _client.from('profiles').update(payload).eq('id', user.id);
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> setPin(String pin) async {
    try {
      await _client.rpc('set_pin', params: {'p_pin': pin});
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<bool> verifyPin(String pin) async {
    try {
      final result = await _client.rpc('verify_pin', params: {'p_pin': pin});
      return result == true;
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (error) {
      throw _mapError(error);
    }
  }

  AuthFailure _mapError(Object error) {
    if (error is AuthFailure) return error;

    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        return AuthFailure(AuthFailureCode.invalidCredentials, error.message);
      }
      if (msg.contains('email not confirmed')) {
        return AuthFailure(AuthFailureCode.emailNotConfirmed, error.message);
      }
      if (msg.contains('already registered') ||
          msg.contains('already exists') ||
          msg.contains('database error saving new user') ||
          msg.contains('profiles_phone_key')) {
        return AuthFailure(AuthFailureCode.userAlreadyExists, error.message);
      }
      return AuthFailure(AuthFailureCode.unknown, error.message);
    }

    if (error is PostgrestException) {
      final msg = error.message.toUpperCase();
      if (msg.contains('PIN_LOCKED')) {
        return AuthFailure(AuthFailureCode.pinLocked, error.message);
      }
      if (msg.contains('PIN_NOT_SET')) {
        return AuthFailure(AuthFailureCode.pinNotSet, error.message);
      }
      if (msg.contains('INVALID_PIN_FORMAT')) {
        return AuthFailure(AuthFailureCode.invalidPinFormat, error.message);
      }
      return AuthFailure(AuthFailureCode.unknown, error.message);
    }

    if (error is SocketException || error is TimeoutException) {
      return AuthFailure(AuthFailureCode.network, error.toString());
    }

    return AuthFailure(AuthFailureCode.unknown, error.toString());
  }
}

/// Safe fallback repository used only when Supabase env vars were not passed.
class UnconfiguredAuthRepository implements AuthRepository {
  const UnconfiguredAuthRepository();

  @override
  Stream<String?> authUserIdStream() => Stream<String?>.value(null);

  @override
  String? currentUserId() => null;

  @override
  Future<UserProfile?> fetchProfile() async => null;

  @override
  Future<void> updateProfile({
    required String fullName,
    String? language,
  }) async {
    throw const AuthFailure(AuthFailureCode.notConfigured);
  }

  @override
  Future<void> setPin(String pin) async {
    throw const AuthFailure(AuthFailureCode.notConfigured);
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    throw const AuthFailure(AuthFailureCode.notConfigured);
  }

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    throw const AuthFailure(AuthFailureCode.notConfigured);
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<bool> verifyPin(String pin) async => false;
}

