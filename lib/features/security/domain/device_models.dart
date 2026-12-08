enum DeviceStatus {
  pending('pending'),
  trusted('trusted'),
  blocked('blocked'),
  removed('removed');

  const DeviceStatus(this.value);
  final String value;

  static DeviceStatus fromString(String? raw) {
    switch (raw?.toLowerCase().trim()) {
      case 'trusted':
        return DeviceStatus.trusted;
      case 'blocked':
        return DeviceStatus.blocked;
      case 'removed':
        return DeviceStatus.removed;
      case 'pending':
      default:
        return DeviceStatus.pending;
    }
  }
}

class RegisteredDevice {
  const RegisteredDevice({
    required this.id,
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.osVersion,
    required this.appVersion,
    required this.model,
    required this.status,
    required this.isCurrentActive,
    this.activeSessionNonce,
    this.sessionRevokedAt,
    this.trustedAt,
    this.coolingOffUntil,
    required this.firstSeenAt,
    required this.lastSeenAt,
    required this.lastLocation,
    required this.isRootedFlag,
  });

  final String id;
  final String deviceId;
  final String name;
  final String platform;
  final String osVersion;
  final String appVersion;
  final String model;
  final DeviceStatus status;
  final bool isCurrentActive;
  final String? activeSessionNonce;
  final DateTime? sessionRevokedAt;
  final DateTime? trustedAt;
  final DateTime? coolingOffUntil;
  final DateTime firstSeenAt;
  final DateTime lastSeenAt;
  final String lastLocation;
  final bool isRootedFlag;

  bool get isInCoolingOff =>
      coolingOffUntil != null && coolingOffUntil!.isAfter(DateTime.now());

  factory RegisteredDevice.fromJson(Map<String, dynamic> json) {
    DateTime? parseDt(Object? v) =>
        v != null ? DateTime.tryParse(v.toString()) : null;

    return RegisteredDevice(
      id: json['id']?.toString() ?? '',
      deviceId: json['device_id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Mobile Device',
      platform: json['platform']?.toString() ?? 'android',
      osVersion: json['os_version']?.toString() ?? '',
      appVersion: json['app_version']?.toString() ?? '1.0.0',
      model: json['model']?.toString() ?? '',
      status: DeviceStatus.fromString(json['status']?.toString()),
      isCurrentActive: json['is_current_active'] == true,
      activeSessionNonce: json['active_session_nonce']?.toString(),
      sessionRevokedAt: parseDt(json['session_revoked_at']),
      trustedAt: parseDt(json['trusted_at']),
      coolingOffUntil: parseDt(json['cooling_off_until']),
      firstSeenAt: parseDt(json['first_seen_at']) ?? DateTime.now(),
      lastSeenAt: parseDt(json['last_seen_at']) ?? DateTime.now(),
      lastLocation: json['last_location']?.toString() ?? 'Phnom Penh, KH',
      isRootedFlag: json['is_rooted_flag'] == true,
    );
  }
}

class DeviceRegistrationResult {
  const DeviceRegistrationResult({
    required this.device,
    required this.sessionNonce,
    required this.isNewDevice,
    required this.requiresTrustVerification,
    required this.kickedOtherDevices,
  });

  final RegisteredDevice device;
  final String sessionNonce;
  final bool isNewDevice;
  final bool requiresTrustVerification;
  final int kickedOtherDevices;

  factory DeviceRegistrationResult.fromJson(Map<String, dynamic> json) {
    final rawDev = json['device'] is Map
        ? Map<String, dynamic>.from(json['device'] as Map)
        : const <String, dynamic>{};
    return DeviceRegistrationResult(
      device: RegisteredDevice.fromJson(rawDev),
      sessionNonce: json['session_nonce']?.toString() ?? '',
      isNewDevice: json['is_new_device'] == true,
      requiresTrustVerification: json['requires_trust_verification'] == true,
      kickedOtherDevices: json['kicked_other_devices'] is int
          ? json['kicked_other_devices'] as int
          : (int.tryParse(json['kicked_other_devices']?.toString() ?? '') ?? 0),
    );
  }
}

class ActiveSessionCheckResult {
  const ActiveSessionCheckResult({
    required this.valid,
    this.reason,
    this.activeDeviceName,
    this.activeDeviceLocation,
  });

  final bool valid;
  final String? reason;
  final String? activeDeviceName;
  final String? activeDeviceLocation;

  bool get kickedByAnotherDevice => reason == 'SIGNED_IN_ON_ANOTHER_DEVICE';
  bool get deviceBlockedOrRemoved =>
      reason == 'DEVICE_BLOCKED' || reason == 'DEVICE_REMOVED';

  factory ActiveSessionCheckResult.fromJson(Map<String, dynamic> json) {
    return ActiveSessionCheckResult(
      valid: json['valid'] == true,
      reason: json['reason']?.toString(),
      activeDeviceName: json['active_device_name']?.toString(),
      activeDeviceLocation: json['active_device_location']?.toString(),
    );
  }
}

class LoginEvent {
  const LoginEvent({
    required this.id,
    this.deviceId,
    required this.deviceName,
    required this.eventType,
    required this.coarseLocation,
    required this.success,
    this.failureReason,
    required this.riskScore,
    required this.createdAt,
  });

  final String id;
  final String? deviceId;
  final String deviceName;
  final String eventType;
  final String coarseLocation;
  final bool success;
  final String? failureReason;
  final int riskScore;
  final DateTime createdAt;

  String localizedTitle({required bool isKm}) {
    return switch (eventType) {
      'login_success' => isKm ? 'ចូលគណនីជោគជ័យ' : 'Successful Login',
      'login_failed' => isKm ? 'ការចូលគណនីបរាជ័យ' : 'Failed Login Attempt',
      'logout' => isKm ? 'ចាកចេញពីគណនី' : 'Signed Out',
      'session_kicked_other_device' => isKm
          ? 'ចាកចេញឧបករណ៍ចាស់ដោយស្វ័យប្រវត្តិ (1 ឧបករណ៍)'
          : 'Previous Device Signed Out (Single-Device Rule)',
      'device_added' => isKm ? 'ឧបករណ៍ថ្មីបានចូលគណនី' : 'New Device Login',
      'device_trusted' => isKm ? 'បានទុកចិត្តឧបករណ៍' : 'Device Trusted',
      'device_removed' => isKm ? 'បានលុបឧបករណ៍' : 'Device Removed',
      'device_blocked' => isKm ? 'បានបិទឧបករណ៍' : 'Device Blocked',
      'pin_changed' => isKm ? 'បានប្តូរលេខ PIN' : 'PIN Changed',
      'password_changed' => isKm ? 'បានប្តូរពាក្យសម្ងាត់' : 'Password Changed',
      '2fa_success' => isKm ? 'ផ្ទៀងផ្ទាត់ 2FA ជោគជ័យ' : '2FA Verified',
      '2fa_failed' => isKm ? 'ផ្ទៀងផ្ទាត់ 2FA បរាជ័យ' : '2FA Failed',
      'account_frozen' => isKm ? 'គណនីត្រូវបានបង្កក' : 'Account Frozen',
      'account_unfrozen' => isKm ? 'គណនីត្រូវបានដោះបង្កក' : 'Account Unfrozen',
      _ => eventType,
    };
  }

  factory LoginEvent.fromJson(Map<String, dynamic> json) {
    return LoginEvent(
      id: json['id']?.toString() ?? '',
      deviceId: json['device_id']?.toString(),
      deviceName: json['device_name']?.toString() ?? 'Mobile Device',
      eventType: json['event_type']?.toString() ?? 'login_success',
      coarseLocation: json['coarse_location']?.toString() ?? 'Phnom Penh, KH',
      success: json['success'] != false,
      failureReason: json['failure_reason']?.toString(),
      riskScore: json['risk_score'] is int
          ? json['risk_score'] as int
          : (int.tryParse(json['risk_score']?.toString() ?? '') ?? 0),
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class LastLoginInfo {
  const LastLoginInfo({
    required this.deviceName,
    required this.coarseLocation,
    required this.createdAt,
  });

  final String deviceName;
  final String coarseLocation;
  final DateTime createdAt;

  factory LastLoginInfo.fromJson(Map<String, dynamic> json) {
    return LastLoginInfo(
      deviceName: json['device_name']?.toString() ?? 'Mobile Device',
      coarseLocation: json['coarse_location']?.toString() ?? 'Phnom Penh, KH',
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

/// Pure single-device & 24h cooling-off policy evaluator (unit-testable).
abstract final class SingleDeviceSessionPolicy {
  /// Returns `true` when [updatedDevice] indicates THIS device lost active ownership
  /// (another device logged in, or this device was blocked/removed).
  static bool shouldForceLogout({
    required String thisDeviceId,
    required String? thisSessionNonce,
    required RegisteredDevice updatedDevice,
  }) {
    // Case 1: Realtime update for THIS device row shows it is no longer active or was blocked/removed
    if (updatedDevice.deviceId == thisDeviceId) {
      if (!updatedDevice.isCurrentActive) return true;
      if (updatedDevice.sessionRevokedAt != null) return true;
      if (updatedDevice.status == DeviceStatus.blocked ||
          updatedDevice.status == DeviceStatus.removed) {
        return true;
      }
      if (thisSessionNonce != null &&
          thisSessionNonce.isNotEmpty &&
          updatedDevice.activeSessionNonce != null &&
          updatedDevice.activeSessionNonce != thisSessionNonce) {
        return true;
      }
      return false;
    }

    // Case 2: Realtime update for ANOTHER device row shows THAT device just became active!
    if (updatedDevice.deviceId != thisDeviceId &&
        updatedDevice.isCurrentActive) {
      return true;
    }

    return false;
  }

  /// 24-hour cooling-off reduced transfer limit for newly trusted devices.
  static BigInt maxTransferMinorForDevice({
    required RegisteredDevice device,
    required String currency,
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final inCooling = device.coolingOffUntil != null &&
        device.coolingOffUntil!.isAfter(clock);
    final isKhr = currency.toUpperCase() == 'KHR';
    if (inCooling) {
      return isKhr ? BigInt.from(80000000) : BigInt.from(20000); // 800,000 KHR / $200
    }
    return isKhr ? BigInt.from(2000000000) : BigInt.from(500000); // 20M KHR / $5,000
  }
}

