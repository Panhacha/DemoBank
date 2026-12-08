import 'dart:io';

import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/domain/security_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Real Supabase RPC implementation of [SecurityRepository].
/// Never logs plaintext PINs, passwords, OTPs, or step-up tokens.
class SupabaseSecurityRepository implements SecurityRepository {
  SupabaseSecurityRepository(this._client);

  final SupabaseClient _client;

  SecurityFailure _mapError(Object error) {
    if (error is SecurityFailure) return error;
    if (error is SocketException) {
      return const SecurityFailure(SecurityFailureCode.network);
    }
    if (error is AuthException) {
      final lower = error.message.toLowerCase();
      if (lower.contains('invalid login') || lower.contains('password')) {
        return const SecurityFailure(SecurityFailureCode.invalidPassword);
      }
      if (lower.contains('network') || lower.contains('socket')) {
        return const SecurityFailure(SecurityFailureCode.network);
      }
      return const SecurityFailure(SecurityFailureCode.unknown);
    }
    if (error is PostgrestException) {
      final msg = '${error.message} ${error.details ?? ''}';
      final upper = msg.toUpperCase();
      if (upper.contains('UNAUTHENTICATED') || upper.contains('UNAUTHORIZED')) {
        return const SecurityFailure(SecurityFailureCode.unauthenticated);
      }
      if (upper.contains('WEAK_PIN') || upper.contains('INVALID_PIN_FORMAT')) {
        return const SecurityFailure(SecurityFailureCode.weakPin);
      }
      if (upper.contains('PIN_SAME_AS_OLD')) {
        return const SecurityFailure(SecurityFailureCode.pinSameAsOld);
      }
      if (upper.contains('PIN_LOCKED')) {
        final match = RegExp(r'PIN_LOCKED:(\d+)').firstMatch(upper);
        final secs = int.tryParse(match?.group(1) ?? '') ?? 300;
        return SecurityFailure(
          SecurityFailureCode.pinLocked,
          remainingSeconds: secs,
        );
      }
      if (upper.contains('INVALID_PIN')) {
        final match = RegExp(r'INVALID_PIN:(\d+)').firstMatch(upper);
        final rem = int.tryParse(match?.group(1) ?? '') ?? 0;
        return SecurityFailure(
          SecurityFailureCode.invalidPin,
          attemptsRemaining: rem,
        );
      }
      if (upper.contains('STEP_UP_REQUIRED')) {
        return const SecurityFailure(SecurityFailureCode.stepUpRequired);
      }
      if (upper.contains('OTP_RATE_LIMITED')) {
        return const SecurityFailure(SecurityFailureCode.otpRateLimited);
      }
      if (upper.contains('OTP_EXPIRED')) {
        return const SecurityFailure(SecurityFailureCode.otpExpired);
      }
      if (upper.contains('OTP_LOCKED')) {
        return const SecurityFailure(SecurityFailureCode.otpLocked);
      }
      if (upper.contains('INVALID_OTP')) {
        return const SecurityFailure(SecurityFailureCode.invalidOtp);
      }
      if (upper.contains('KYC_NAME_MISMATCH')) {
        return const SecurityFailure(SecurityFailureCode.kycNameMismatch);
      }
    }
    final raw = error.toString().toLowerCase();
    if (raw.contains('socket') ||
        raw.contains('network') ||
        raw.contains('failed host lookup')) {
      return const SecurityFailure(SecurityFailureCode.network);
    }
    return const SecurityFailure(SecurityFailureCode.unknown);
  }

  @override
  Future<UserSecurityStatus> getSecurityStatus() async {
    try {
      final raw = await _client.rpc<dynamic>('get_my_security_status');
      if (raw is Map) {
        return UserSecurityStatus.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<PinVerifyResult> verifyPinWithStepUp({
    required String pin,
    String action = 'any',
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'verify_pin_with_step_up',
        params: {'p_pin': pin, 'p_action': action},
      );
      if (raw is Map) {
        return PinVerifyResult.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<bool> verifyStepUp({
    required String token,
    String requiredAction = 'any',
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'verify_step_up',
        params: {
          'p_token': token,
          'p_required_action': requiredAction,
          'p_consume': false,
        },
      );
      return raw == true;
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> changePin({
    required String oldPin,
    required String newPin,
    String? stepUpToken,
  }) async {
    try {
      await _client.rpc<dynamic>(
        'change_pin',
        params: {
          'p_old_pin': oldPin,
          'p_new_pin': newPin,
          'p_step_up_token': stepUpToken,
        },
      );
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> setBiometricPreference({
    required bool enabled,
    String? stepUpToken,
  }) async {
    try {
      await _client.rpc<dynamic>(
        'set_biometric_preference',
        params: {
          'p_enabled': enabled,
          'p_step_up_token': stepUpToken,
        },
      );
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String stepUpToken,
  }) async {
    try {
      final user = _client.auth.currentUser;
      final email = user?.email;
      if (user == null || email == null || email.isEmpty) {
        throw const SecurityFailure(SecurityFailureCode.unauthenticated);
      }

      // Re-verify old password first via Supabase Auth
      await _client.auth.signInWithPassword(
        email: email,
        password: currentPassword,
      );

      // Update password via Supabase Auth (uses server-side bcrypt/argon2)
      await _client.auth.updateUser(UserAttributes(password: newPassword));

      // Record server-side audit log & security notification (consumes step-up token)
      await _client.rpc<dynamic>(
        'record_password_changed',
        params: {'p_step_up_token': stepUpToken},
      );
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<MockOtpChallenge> requestMockPinResetOtp({
    String channel = 'sms',
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'request_mock_pin_reset_otp',
        params: {'p_channel': channel},
      );
      if (raw is Map) {
        return MockOtpChallenge.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> resetPinWithMockOtp({
    required String otp,
    required String newPin,
    required String kycNameConfirm,
  }) async {
    try {
      await _client.rpc<dynamic>(
        'reset_pin_with_mock_otp',
        params: {
          'p_otp': otp,
          'p_new_pin': newPin,
          'p_kyc_name_confirm': kycNameConfirm,
        },
      );
    } catch (e) {
      throw _mapError(e);
    }
  }
}

class EmptySecurityRepository implements SecurityRepository {
  const EmptySecurityRepository();

  @override
  Future<UserSecurityStatus> getSecurityStatus() async =>
      const UserSecurityStatus(
        hasPin: false,
        pinAttempts: 0,
        lockoutRemainingSeconds: 0,
        biometricEnabled: false,
        mfaEnabled: false,
        securityLevel: 1,
        accountStatus: 'active',
      );

  @override
  Future<PinVerifyResult> verifyPinWithStepUp({
    required String pin,
    String action = 'any',
  }) async =>
      const PinVerifyResult(
        verified: false,
        locked: false,
        attemptsRemaining: 5,
        remainingSeconds: 0,
      );

  @override
  Future<bool> verifyStepUp({
    required String token,
    String requiredAction = 'any',
  }) async =>
      false;

  @override
  Future<void> changePin({
    required String oldPin,
    required String newPin,
    String? stepUpToken,
  }) async {}

  @override
  Future<void> setBiometricPreference({
    required bool enabled,
    String? stepUpToken,
  }) async {}

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String stepUpToken,
  }) async {}

  @override
  Future<MockOtpChallenge> requestMockPinResetOtp({
    String channel = 'sms',
  }) async =>
      MockOtpChallenge(
        challengeId: 'empty',
        channel: channel,
        destinationMasked: '***0000',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        isMock: true,
      );

  @override
  Future<void> resetPinWithMockOtp({
    required String otp,
    required String newPin,
    required String kycNameConfirm,
  }) async {}
}

