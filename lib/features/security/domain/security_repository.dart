import 'package:demo_bank_app/features/security/domain/security_models.dart';

/// Central security repository contract (Module 8 Phase 1).
/// All security decisions (PIN hash check, lockout, step-up token, OTP) run SERVER-SIDE.
abstract interface class SecurityRepository {
  Future<UserSecurityStatus> getSecurityStatus();

  Future<PinVerifyResult> verifyPinWithStepUp({
    required String pin,
    String action = 'any',
  });

  Future<bool> verifyStepUp({
    required String token,
    String requiredAction = 'any',
  });

  Future<void> changePin({
    required String oldPin,
    required String newPin,
    String? stepUpToken,
  });

  Future<void> setBiometricPreference({
    required bool enabled,
    String? stepUpToken,
  });

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String stepUpToken,
  });

  Future<MockOtpChallenge> requestMockPinResetOtp({String channel = 'sms'});

  Future<void> resetPinWithMockOtp({
    required String otp,
    required String newPin,
    required String kycNameConfirm,
  });
}

