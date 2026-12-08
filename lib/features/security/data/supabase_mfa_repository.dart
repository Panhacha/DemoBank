import 'dart:io';

import 'package:demo_bank_app/features/security/domain/mfa_models.dart';
import 'package:demo_bank_app/features/security/domain/mfa_repository.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Real Supabase RPC implementation for Module 8 Phase 2 (2FA).
/// Never logs TOTP secrets, OTP codes, recovery codes, or step-up tokens.
class SupabaseMfaRepository implements MfaRepository {
  SupabaseMfaRepository(this._client);

  final SupabaseClient _client;

  SecurityFailure _mapError(Object error) {
    if (error is SecurityFailure) return error;
    if (error is SocketException) {
      return const SecurityFailure(SecurityFailureCode.network);
    }
    if (error is PostgrestException) {
      final upper = '${error.message} ${error.details ?? ''}'.toUpperCase();
      if (upper.contains('UNAUTHENTICATED') || upper.contains('UNAUTHORIZED')) {
        return const SecurityFailure(SecurityFailureCode.unauthenticated);
      }
      if (upper.contains('STEP_UP_REQUIRED')) {
        return const SecurityFailure(SecurityFailureCode.stepUpRequired);
      }
      if (upper.contains('MFA_LOCKED') || upper.contains('OTP_LOCKED')) {
        return const SecurityFailure(SecurityFailureCode.otpLocked);
      }
      if (upper.contains('OTP_RATE_LIMITED')) {
        return const SecurityFailure(SecurityFailureCode.otpRateLimited);
      }
      if (upper.contains('OTP_EXPIRED')) {
        return const SecurityFailure(SecurityFailureCode.otpExpired);
      }
      if (upper.contains('INVALID_MFA_CODE') ||
          upper.contains('INVALID_OTP') ||
          upper.contains('INVALID_RECOVERY_CODE')) {
        return const SecurityFailure(SecurityFailureCode.invalidOtp);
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

  List<String> _extractCodes(dynamic raw) {
    if (raw is Map && raw['recovery_codes'] is List) {
      return (raw['recovery_codes'] as List)
          .map((e) => e.toString())
          .toList(growable: false);
    }
    return const [];
  }

  @override
  Future<MfaStatusSummary> getMfaStatus({String? deviceId}) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'check_mfa_device_remembered',
        params: {'p_device_id': deviceId},
      );
      if (raw is Map) {
        return MfaStatusSummary.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<TotpEnrollmentPayload> enrollTotp({required String stepUpToken}) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'enroll_totp',
        params: {'p_step_up_token': stepUpToken},
      );
      if (raw is Map) {
        return TotpEnrollmentPayload.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<String>> verifyTotpEnrollment({
    required String factorId,
    required String code,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'verify_totp_enrollment',
        params: {'p_factor_id': factorId, 'p_code': code},
      );
      return _extractCodes(raw);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<MockOtpChallenge> enrollMockSmsMfa({
    required String stepUpToken,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'enroll_mock_sms_mfa',
        params: {'p_step_up_token': stepUpToken},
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
  Future<List<String>> verifyMockSmsMfaEnrollment({
    required String code,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'verify_mock_sms_mfa_enrollment',
        params: {'p_code': code},
      );
      return _extractCodes(raw);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<MockOtpChallenge> requestMfaSmsCode() async {
    try {
      final raw = await _client.rpc<dynamic>('request_mfa_sms_code');
      if (raw is Map) {
        return MockOtpChallenge.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<MfaVerifyResult> verifyMfa({
    required String code,
    String? deviceId,
    bool rememberDevice = false,
    String action = 'any',
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'verify_mfa',
        params: {
          'p_code': code,
          'p_device_id': deviceId,
          'p_remember_device': rememberDevice,
          'p_action': action,
        },
      );
      if (raw is Map) {
        return MfaVerifyResult.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<String>> generateRecoveryCodes({
    required String stepUpToken,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'generate_recovery_codes',
        params: {'p_step_up_token': stepUpToken},
      );
      return _extractCodes(raw);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<MfaVerifyResult> useRecoveryCode({
    required String code,
    String action = 'any',
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'use_recovery_code',
        params: {'p_code': code, 'p_action': action},
      );
      if (raw is Map) {
        return MfaVerifyResult.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> disableMfa({required String stepUpToken}) async {
    try {
      await _client.rpc<dynamic>(
        'disable_mfa',
        params: {'p_step_up_token': stepUpToken},
      );
    } catch (e) {
      throw _mapError(e);
    }
  }
}

class EmptyMfaRepository implements MfaRepository {
  const EmptyMfaRepository();

  @override
  Future<MfaStatusSummary> getMfaStatus({String? deviceId}) async =>
      const MfaStatusSummary(
        mfaEnabled: false,
        isDeviceRemembered: false,
        unusedRecoveryCodes: 0,
      );

  @override
  Future<TotpEnrollmentPayload> enrollTotp({required String stepUpToken}) async =>
      const TotpEnrollmentPayload(
        factorId: 'empty',
        manualKey: 'JBSWY3DPEHPK3PXP',
        otpauthUri: 'otpauth://totp/DemoBank:demo?secret=JBSWY3DPEHPK3PXP&issuer=DemoBank',
        issuer: 'DemoBank',
        accountLabel: 'demo',
      );

  @override
  Future<List<String>> verifyTotpEnrollment({
    required String factorId,
    required String code,
  }) async =>
      const [];

  @override
  Future<MockOtpChallenge> enrollMockSmsMfa({
    required String stepUpToken,
  }) async =>
      MockOtpChallenge(
        challengeId: 'empty',
        channel: 'sms',
        destinationMasked: '***0000',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        isMock: true,
      );

  @override
  Future<List<String>> verifyMockSmsMfaEnrollment({
    required String code,
  }) async =>
      const [];

  @override
  Future<MockOtpChallenge> requestMfaSmsCode() async => MockOtpChallenge(
        challengeId: 'empty',
        channel: 'sms',
        destinationMasked: '***0000',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        isMock: true,
      );

  @override
  Future<MfaVerifyResult> verifyMfa({
    required String code,
    String? deviceId,
    bool rememberDevice = false,
    String action = 'any',
  }) async =>
      const MfaVerifyResult(verified: false);

  @override
  Future<List<String>> generateRecoveryCodes({
    required String stepUpToken,
  }) async =>
      const [];

  @override
  Future<MfaVerifyResult> useRecoveryCode({
    required String code,
    String action = 'any',
  }) async =>
      const MfaVerifyResult(verified: false);

  @override
  Future<void> disableMfa({required String stepUpToken}) async {}
}

