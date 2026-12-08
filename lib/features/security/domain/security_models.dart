/// Safe user security summary returned by `get_my_security_status()` RPC.
/// Never contains `pin_hash` or any secret material.
class UserSecurityStatus {
  const UserSecurityStatus({
    required this.hasPin,
    this.pinSetAt,
    required this.pinAttempts,
    this.pinLockedUntil,
    required this.lockoutRemainingSeconds,
    this.passwordChangedAt,
    required this.biometricEnabled,
    required this.mfaEnabled,
    this.mfaMethod,
    this.mfaEnrolledAt,
    required this.securityLevel,
    required this.accountStatus,
    this.frozenAt,
    this.frozenReason,
  });

  final bool hasPin;
  final DateTime? pinSetAt;
  final int pinAttempts;
  final DateTime? pinLockedUntil;
  final int lockoutRemainingSeconds;
  final DateTime? passwordChangedAt;
  final bool biometricEnabled;
  final bool mfaEnabled;
  final String? mfaMethod;
  final DateTime? mfaEnrolledAt;
  final int securityLevel;
  final String accountStatus;
  final DateTime? frozenAt;
  final String? frozenReason;

  bool get isPinLocked =>
      lockoutRemainingSeconds > 0 ||
      (pinLockedUntil != null && pinLockedUntil!.isAfter(DateTime.now()));

  bool get isFrozen => accountStatus != 'active';

  factory UserSecurityStatus.fromJson(Map<String, dynamic> json) {
    DateTime? parseDt(Object? v) =>
        v != null ? DateTime.tryParse(v.toString()) : null;
    int parseInt(Object? v, [int fallback = 0]) =>
        v is int ? v : (int.tryParse(v?.toString() ?? '') ?? fallback);

    return UserSecurityStatus(
      hasPin: json['has_pin'] == true,
      pinSetAt: parseDt(json['pin_set_at']),
      pinAttempts: parseInt(json['pin_attempts']),
      pinLockedUntil: parseDt(json['pin_locked_until']),
      lockoutRemainingSeconds: parseInt(json['lockout_remaining_seconds']),
      passwordChangedAt: parseDt(json['password_changed_at']),
      biometricEnabled: json['biometric_enabled'] == true,
      mfaEnabled: json['mfa_enabled'] == true,
      mfaMethod: json['mfa_method']?.toString(),
      mfaEnrolledAt: parseDt(json['mfa_enrolled_at']),
      securityLevel: parseInt(json['security_level'], 1),
      accountStatus: json['account_status']?.toString() ?? 'active',
      frozenAt: parseDt(json['frozen_at']),
      frozenReason: json['frozen_reason']?.toString(),
    );
  }
}

/// Short-lived 5-minute step-up authorization token held in memory ONLY.
class StepUpToken {
  const StepUpToken({
    required this.token,
    required this.expiresAt,
    required this.actionScope,
  });

  final String token;
  final DateTime expiresAt;
  final String actionScope;

  bool isValidFor(String action, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    if (!expiresAt.isAfter(clock)) return false;
    return actionScope == 'any' || actionScope == action;
  }
}

class PinVerifyResult {
  const PinVerifyResult({
    required this.verified,
    required this.locked,
    required this.attemptsRemaining,
    required this.remainingSeconds,
    this.lockedUntil,
    this.stepUpToken,
  });

  final bool verified;
  final bool locked;
  final int attemptsRemaining;
  final int remainingSeconds;
  final DateTime? lockedUntil;
  final StepUpToken? stepUpToken;

  factory PinVerifyResult.fromJson(Map<String, dynamic> json) {
    final verified = json['verified'] == true;
    final tokenStr = json['step_up_token']?.toString();
    final expiresAt = json['expires_at'] != null
        ? DateTime.tryParse(json['expires_at'].toString())
        : null;
    final lockedUntil = json['locked_until'] != null
        ? DateTime.tryParse(json['locked_until'].toString())
        : null;
    int parseInt(Object? v) =>
        v is int ? v : (int.tryParse(v?.toString() ?? '') ?? 0);

    return PinVerifyResult(
      verified: verified,
      locked: json['locked'] == true,
      attemptsRemaining: parseInt(json['attempts_remaining']),
      remainingSeconds: parseInt(json['remaining_seconds']),
      lockedUntil: lockedUntil,
      stepUpToken: (verified && tokenStr != null && expiresAt != null)
          ? StepUpToken(
              token: tokenStr,
              expiresAt: expiresAt,
              actionScope: json['action_scope']?.toString() ?? 'any',
            )
          : null,
    );
  }
}

/// MOCK OTP challenge metadata returned for Forgot PIN demo flow.
class MockOtpChallenge {
  const MockOtpChallenge({
    required this.challengeId,
    required this.channel,
    required this.destinationMasked,
    required this.expiresAt,
    required this.isMock,
    this.demoMockCode,
  });

  final String challengeId;
  final String channel;
  final String destinationMasked;
  final DateTime expiresAt;
  final bool isMock;

  /// Only present in DEMO/MOCK mode so the learner can test OTP verification.
  final String? demoMockCode;

  factory MockOtpChallenge.fromJson(Map<String, dynamic> json) {
    return MockOtpChallenge(
      challengeId: json['challenge_id']?.toString() ?? '',
      channel: json['channel']?.toString() ?? 'sms',
      destinationMasked: json['destination_masked']?.toString() ?? '***',
      expiresAt: json['expires_at'] != null
          ? (DateTime.tryParse(json['expires_at'].toString()) ??
              DateTime.now().add(const Duration(minutes: 5)))
          : DateTime.now().add(const Duration(minutes: 5)),
      isMock: json['is_mock'] != false,
      demoMockCode: json['demo_mock_code']?.toString(),
    );
  }
}

enum SecurityFailureCode {
  unauthenticated,
  weakPin,
  pinSameAsOld,
  invalidPin,
  pinLocked,
  stepUpRequired,
  invalidOtp,
  otpExpired,
  otpLocked,
  otpRateLimited,
  kycNameMismatch,
  invalidPassword,
  network,
  unknown,
}

class SecurityFailure implements Exception {
  const SecurityFailure(
    this.code, {
    this.remainingSeconds = 0,
    this.attemptsRemaining = 0,
  });

  final SecurityFailureCode code;
  final int remainingSeconds;
  final int attemptsRemaining;

  String localizedMessage({required bool isKm}) {
    return switch (code) {
      SecurityFailureCode.unauthenticated => isKm
          ? 'សូមចូលគណនីម្តងទៀតដើម្បីបន្ត។'
          : 'Please sign in again to continue.',
      SecurityFailureCode.weakPin => isKm
          ? 'លេខ PIN ងាយទាយពេក។ សូមជ្រើសរើសលេខ 6 ខ្ទង់ដែលរឹងមាំជាងនេះ។'
          : 'PIN is too weak. Choose a stronger 6-digit PIN.',
      SecurityFailureCode.pinSameAsOld => isKm
          ? 'លេខ PIN ថ្មីមិនអាចដូចលេខ PIN ចាស់បានទេ។'
          : 'New PIN must be different from your current PIN.',
      SecurityFailureCode.invalidPin => isKm
          ? 'លេខ PIN មិនត្រឹមត្រូវទេ${attemptsRemaining > 0 ? ' (នៅសល់ $attemptsRemaining ដង)' : ''}។'
          : 'Incorrect PIN${attemptsRemaining > 0 ? ' ($attemptsRemaining attempt(s) left)' : ''}.',
      SecurityFailureCode.pinLocked => isKm
          ? 'លេខ PIN ត្រូវបានចាក់សោរជាបណ្ដោះអាសន្នដោយសារបញ្ចូលខុសច្រើនដង។'
          : 'PIN is temporarily locked due to too many failed attempts.',
      SecurityFailureCode.stepUpRequired => isKm
          ? 'សូមផ្ទៀងផ្ទាត់លេខ PIN ឬស្កេនជីវមាត្រជាមុនសិន។'
          : 'Fresh PIN or biometric verification is required for this action.',
      SecurityFailureCode.invalidOtp => isKm
          ? 'លេខកូដ OTP មិនត្រឹមត្រូវទេ។'
          : 'Invalid verification code.',
      SecurityFailureCode.otpExpired => isKm
          ? 'លេខកូដ OTP ផុតកំណត់ហើយ។ សូមស្នើសុំកូដថ្មី។'
          : 'Verification code expired. Please request a new one.',
      SecurityFailureCode.otpLocked => isKm
          ? 'បញ្ចូល OTP ខុសច្រើនដងពេក។ សូមស្នើសុំកូដថ្មី។'
          : 'Too many wrong OTP attempts. Please request a new code.',
      SecurityFailureCode.otpRateLimited => isKm
          ? 'អ្នកបានស្នើសុំ OTP ច្រើនដងពេក (អតិបរមា 3 ដងក្នុង 15 នាទី)។'
          : 'Too many OTP requests (maximum 3 per 15 minutes).',
      SecurityFailureCode.kycNameMismatch => isKm
          ? 'ឈ្មោះពេញមិនត្រូវគ្នានឹងព័ត៌មានដែលបានចុះឈ្មោះទេ។'
          : 'Full name does not match your registered profile.',
      SecurityFailureCode.invalidPassword => isKm
          ? 'ពាក្យសម្ងាត់ចាស់មិនត្រឹមត្រូវទេ។'
          : 'Current password is incorrect.',
      SecurityFailureCode.network => isKm
          ? 'មិនមានការភ្ជាប់អ៊ីនធឺណិតទេ។ សូមពិនិត្យបណ្តាញ ហើយសាកល្បងម្តងទៀត។'
          : 'No internet connection. Please check your network and try again.',
      SecurityFailureCode.unknown => isKm
          ? 'មានបញ្ហាសុវត្ថិភាពកើតឡើង។ សូមព្យាយាមម្តងទៀត។'
          : 'Could not complete security request. Please try again.',
    };
  }

  @override
  String toString() => 'SecurityFailure($code)';
}

/// Abstract SMS OTP gateway interface (Module 8 global rule).
/// Production apps connect a licensed SMS provider on the server.
abstract interface class SmsOtpGateway {
  bool get isMock;

  Future<MockOtpChallenge> sendOtp({required String channel});
}

/// Clearly marked MOCK SMS OTP gateway backed by server `request_mock_pin_reset_otp`.
class MockSmsOtpGateway implements SmsOtpGateway {
  MockSmsOtpGateway(this._requester);

  final Future<MockOtpChallenge> Function(String channel) _requester;

  @override
  bool get isMock => true;

  @override
  Future<MockOtpChallenge> sendOtp({required String channel}) =>
      _requester(channel);
}

