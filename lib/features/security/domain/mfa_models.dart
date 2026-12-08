import 'package:demo_bank_app/features/security/domain/security_models.dart';

enum MfaMethod {
  totp('totp'),
  sms('sms');

  const MfaMethod(this.value);
  final String value;

  static MfaMethod? fromString(String? raw) {
    switch (raw?.toLowerCase().trim()) {
      case 'totp':
        return MfaMethod.totp;
      case 'sms':
        return MfaMethod.sms;
      default:
        return null;
    }
  }
}

/// Returned ONCE during TOTP enrollment for QR + manual entry.
class TotpEnrollmentPayload {
  const TotpEnrollmentPayload({
    required this.factorId,
    required this.manualKey,
    required this.otpauthUri,
    required this.issuer,
    required this.accountLabel,
  });

  final String factorId;
  final String manualKey;
  final String otpauthUri;
  final String issuer;
  final String accountLabel;

  factory TotpEnrollmentPayload.fromJson(Map<String, dynamic> json) {
    return TotpEnrollmentPayload(
      factorId: json['factor_id']?.toString() ?? '',
      manualKey: json['manual_key']?.toString() ?? '',
      otpauthUri: json['otpauth_uri']?.toString() ?? '',
      issuer: json['issuer']?.toString() ?? 'DemoBank',
      accountLabel: json['account_label']?.toString() ?? '',
    );
  }
}

class MfaStatusSummary {
  const MfaStatusSummary({
    required this.mfaEnabled,
    this.method,
    this.enrolledAt,
    required this.isDeviceRemembered,
    this.rememberedUntil,
    required this.unusedRecoveryCodes,
  });

  final bool mfaEnabled;
  final MfaMethod? method;
  final DateTime? enrolledAt;
  final bool isDeviceRemembered;
  final DateTime? rememberedUntil;
  final int unusedRecoveryCodes;

  factory MfaStatusSummary.fromJson(Map<String, dynamic> json) {
    DateTime? parseDt(Object? v) =>
        v != null ? DateTime.tryParse(v.toString()) : null;
    int parseInt(Object? v) =>
        v is int ? v : (int.tryParse(v?.toString() ?? '') ?? 0);

    return MfaStatusSummary(
      mfaEnabled: json['mfa_enabled'] == true,
      method: MfaMethod.fromString(json['mfa_method']?.toString()),
      enrolledAt: parseDt(json['mfa_enrolled_at']),
      isDeviceRemembered: json['is_remembered'] == true,
      rememberedUntil: parseDt(json['remembered_until']),
      unusedRecoveryCodes: parseInt(json['unused_recovery_codes']),
    );
  }
}

class MfaVerifyResult {
  const MfaVerifyResult({
    required this.verified,
    this.stepUpToken,
    this.rememberedUntil,
    this.remainingRecoveryCodes,
  });

  final bool verified;
  final StepUpToken? stepUpToken;
  final DateTime? rememberedUntil;
  final int? remainingRecoveryCodes;

  factory MfaVerifyResult.fromJson(Map<String, dynamic> json) {
    final tokenStr = json['step_up_token']?.toString();
    final expiresAt = json['expires_at'] != null
        ? DateTime.tryParse(json['expires_at'].toString())
        : null;
    final remUntil = json['remembered_until'] != null
        ? DateTime.tryParse(json['remembered_until'].toString())
        : null;
    final remCodes = json['remaining_recovery_codes'] is int
        ? json['remaining_recovery_codes'] as int
        : int.tryParse(json['remaining_recovery_codes']?.toString() ?? '');

    return MfaVerifyResult(
      verified: json['verified'] == true,
      stepUpToken: (tokenStr != null && expiresAt != null)
          ? StepUpToken(
              token: tokenStr,
              expiresAt: expiresAt,
              actionScope: 'any',
            )
          : null,
      rememberedUntil: remUntil,
      remainingRecoveryCodes: remCodes,
    );
  }
}

/// Central Step-Up 2FA Policy (Module 8 Phase 2).
abstract final class MfaStepUpPolicy {
  /// Actions that ALWAYS require 2FA when 2FA is enabled (cannot be bypassed by 30-day remember).
  static const Set<String> alwaysRequireMfaActions = {
    'new_device_login',
    'unfreeze_account',
    'change_contact',
    'disable_mfa',
    'new_recipient_large_transfer',
  };

  /// Threshold for large transfers requiring 2FA step-up: $500 USD / 2,000,000 KHR.
  static final BigInt largeTransferThresholdUsdMinor = BigInt.from(50000);
  static final BigInt largeTransferThresholdKhrMinor = BigInt.from(200000000);

  static bool requiresMfa({
    required String action,
    required bool mfaEnabled,
    required bool isDeviceRemembered,
    BigInt? transferAmountMinor,
    String? currency,
    bool isNewRecipient = false,
  }) {
    if (!mfaEnabled) return false;
    if (alwaysRequireMfaActions.contains(action)) return true;

    if (action == 'transfer' && transferAmountMinor != null) {
      final threshold = (currency?.toUpperCase() == 'KHR')
          ? largeTransferThresholdKhrMinor
          : largeTransferThresholdUsdMinor;
      if (transferAmountMinor >= threshold) return true;
      if (isNewRecipient && transferAmountMinor >= (threshold ~/ BigInt.from(2))) {
        return true;
      }
    }

    if (action == 'login') {
      return !isDeviceRemembered;
    }

    return false;
  }
}

