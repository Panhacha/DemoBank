import 'package:demo_bank_app/features/security/domain/device_models.dart';

abstract interface class DeviceRepository {
  /// Registers current device as the SOLE active device for this account,
  /// automatically revoking any previously active device.
  Future<DeviceRegistrationResult> registerCurrentDevice({
    required String deviceId,
    required String name,
    required String platform,
    required String osVersion,
    required String model,
    String appVersion = '1.0.0',
    String coarseLocation = 'Phnom Penh, KH',
    bool isRooted = false,
  });

  /// Server-side verification that this device + nonce is still the active session.
  Future<ActiveSessionCheckResult> verifyActiveSession({
    required String deviceId,
    String? sessionNonce,
  });

  Future<List<RegisteredDevice>> fetchMyDevices();

  Future<RegisteredDevice> trustDevice({
    required String deviceId,
    required String stepUpToken,
  });

  Future<bool> removeDevice({
    required String id,
    required String stepUpToken,
  });

  Future<bool> blockDevice({
    required String id,
    required String stepUpToken,
  });

  Future<int> revokeAllOtherDevices({
    required String currentDeviceId,
    required String stepUpToken,
  });

  /// Calls Supabase Auth (`signOut(scope: others)` + Edge Function) to revoke other JWT sessions.
  Future<void> revokeOtherAuthSessions();

  Future<List<LoginEvent>> fetchLoginActivity({
    String filter = 'all',
    int limit = 40,
  });

  Future<LastLoginInfo?> fetchLastLoginInfo();

  /// Supabase Realtime stream of `public.devices` changes for instant single-device kick-out!
  Stream<RegisteredDevice> watchMyDevicesRealtime();
}

