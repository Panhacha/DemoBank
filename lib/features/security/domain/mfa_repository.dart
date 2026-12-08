import 'package:demo_bank_app/features/security/domain/mfa_models.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';

abstract interface class MfaRepository {
  Future<MfaStatusSummary> getMfaStatus({String? deviceId});

  Future<TotpEnrollmentPayload> enrollTotp({required String stepUpToken});

  /// Returns the 10 single-use recovery codes ONCE on successful verification.
  Future<List<String>> verifyTotpEnrollment({
    required String factorId,
    required String code,
  });

  /// MOCK SMS 2FA enrollment starter.
  Future<MockOtpChallenge> enrollMockSmsMfa({required String stepUpToken});

  /// Verifies MOCK SMS enrollment and returns 10 recovery codes ONCE.
  Future<List<String>> verifyMockSmsMfaEnrollment({required String code});

  /// Sends MOCK SMS 2FA challenge code.
  Future<MockOtpChallenge> requestMfaSmsCode();

  Future<MfaVerifyResult> verifyMfa({
    required String code,
    String? deviceId,
    bool rememberDevice = false,
    String action = 'any',
  });

  Future<List<String>> generateRecoveryCodes({required String stepUpToken});

  Future<MfaVerifyResult> useRecoveryCode({
    required String code,
    String action = 'any',
  });

  Future<void> disableMfa({required String stepUpToken});
}

