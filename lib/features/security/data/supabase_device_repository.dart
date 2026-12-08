import 'dart:async';
import 'dart:io';

import 'package:demo_bank_app/features/security/domain/device_models.dart';
import 'package:demo_bank_app/features/security/domain/device_repository.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Real Supabase implementation of [DeviceRepository] enforcing STRICT 1-device-per-account.
class SupabaseDeviceRepository implements DeviceRepository {
  SupabaseDeviceRepository(this._client);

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
  Future<DeviceRegistrationResult> registerCurrentDevice({
    required String deviceId,
    required String name,
    required String platform,
    required String osVersion,
    required String model,
    String appVersion = '1.0.0',
    String coarseLocation = 'Phnom Penh, KH',
    bool isRooted = false,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'register_device',
        params: {
          'p_device_id': deviceId,
          'p_name': name,
          'p_platform': platform,
          'p_os_version': osVersion,
          'p_app_version': appVersion,
          'p_model': model,
          'p_coarse_location': coarseLocation,
          'p_is_rooted': isRooted,
        },
      );
      if (raw is Map) {
        final result =
            DeviceRegistrationResult.fromJson(Map<String, dynamic>.from(raw));
        // Also revoke any other active Supabase Auth sessions immediately!
        if (result.kickedOtherDevices > 0) {
          unawaited(revokeOtherAuthSessions());
        }
        return result;
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<ActiveSessionCheckResult> verifyActiveSession({
    required String deviceId,
    String? sessionNonce,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'verify_active_device_session',
        params: {
          'p_device_id': deviceId,
          'p_session_nonce': sessionNonce,
        },
      );
      if (raw is Map) {
        return ActiveSessionCheckResult.fromJson(
          Map<String, dynamic>.from(raw),
        );
      }
      return const ActiveSessionCheckResult(valid: true);
    } catch (_) {
      // Do not falsely kick out user on transient offline blip; next online check enforces!
      return const ActiveSessionCheckResult(valid: true);
    }
  }

  @override
  Future<List<RegisteredDevice>> fetchMyDevices() async {
    try {
      final raw = await _client.rpc<dynamic>('get_my_devices');
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => RegisteredDevice.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<RegisteredDevice> trustDevice({
    required String deviceId,
    required String stepUpToken,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'trust_device',
        params: {
          'p_device_id': deviceId,
          'p_step_up_token': stepUpToken,
        },
      );
      if (raw is Map) {
        return RegisteredDevice.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const SecurityFailure(SecurityFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<bool> removeDevice({
    required String id,
    required String stepUpToken,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'remove_device',
        params: {'p_id': id, 'p_step_up_token': stepUpToken},
      );
      unawaited(revokeOtherAuthSessions());
      return raw == true;
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<bool> blockDevice({
    required String id,
    required String stepUpToken,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'block_device',
        params: {'p_id': id, 'p_step_up_token': stepUpToken},
      );
      unawaited(revokeOtherAuthSessions());
      return raw == true;
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<int> revokeAllOtherDevices({
    required String currentDeviceId,
    required String stepUpToken,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'revoke_all_other_devices',
        params: {
          'p_current_device_id': currentDeviceId,
          'p_step_up_token': stepUpToken,
        },
      );
      await revokeOtherAuthSessions();
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return int.tryParse(raw?.toString() ?? '') ?? 0;
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> revokeOtherAuthSessions() async {
    try {
      // 1. Built-in Supabase GoTrue signOut(scope: others) revokes other refresh tokens immediately
      await _client.auth.signOut(scope: SignOutScope.others);
    } catch (_) {}
    try {
      // 2. Also invoke Edge Function `revoke_other_sessions` if deployed
      await _client.functions.invoke('revoke_other_sessions');
    } catch (_) {
      // Graceful fallback if Edge Function is not yet deployed
    }
  }

  @override
  Future<List<LoginEvent>> fetchLoginActivity({
    String filter = 'all',
    int limit = 40,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'get_my_login_activity',
        params: {'p_filter': filter, 'p_limit': limit},
      );
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => LoginEvent.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<LastLoginInfo?> fetchLastLoginInfo() async {
    try {
      final raw = await _client.rpc<dynamic>('get_last_login_info');
      if (raw is Map) {
        return LastLoginInfo.fromJson(Map<String, dynamic>.from(raw));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<RegisteredDevice> watchMyDevicesRealtime() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      return const Stream<RegisteredDevice>.empty();
    }

    final controller = StreamController<RegisteredDevice>.broadcast();
    final channel = _client.channel(
      'm8-single-device-$userId-${DateTime.now().microsecondsSinceEpoch}',
    );

    channel
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'devices',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (payload) {
          final rec = payload.newRecord;
          if (rec.isEmpty || controller.isClosed) return;
          controller.add(
            RegisteredDevice.fromJson(Map<String, dynamic>.from(rec)),
          );
        },
      )
      ..subscribe();

    controller.onCancel = () async {
      await _client.removeChannel(channel);
      if (!controller.isClosed) {
        await controller.close();
      }
    };

    return controller.stream;
  }
}

class EmptyDeviceRepository implements DeviceRepository {
  const EmptyDeviceRepository();

  @override
  Future<DeviceRegistrationResult> registerCurrentDevice({
    required String deviceId,
    required String name,
    required String platform,
    required String osVersion,
    required String model,
    String appVersion = '1.0.0',
    String coarseLocation = 'Phnom Penh, KH',
    bool isRooted = false,
  }) async {
    final now = DateTime.now();
    return DeviceRegistrationResult(
      device: RegisteredDevice(
        id: 'local-$deviceId',
        deviceId: deviceId,
        name: name,
        platform: platform,
        osVersion: osVersion,
        appVersion: appVersion,
        model: model,
        status: DeviceStatus.trusted,
        isCurrentActive: true,
        activeSessionNonce: 'local-nonce',
        firstSeenAt: now,
        lastSeenAt: now,
        lastLocation: coarseLocation,
        isRootedFlag: isRooted,
      ),
      sessionNonce: 'local-nonce',
      isNewDevice: false,
      requiresTrustVerification: false,
      kickedOtherDevices: 0,
    );
  }

  @override
  Future<ActiveSessionCheckResult> verifyActiveSession({
    required String deviceId,
    String? sessionNonce,
  }) async =>
      const ActiveSessionCheckResult(valid: true);

  @override
  Future<List<RegisteredDevice>> fetchMyDevices() async => const [];

  @override
  Future<RegisteredDevice> trustDevice({
    required String deviceId,
    required String stepUpToken,
  }) async {
    final now = DateTime.now();
    return RegisteredDevice(
      id: 'local-$deviceId',
      deviceId: deviceId,
      name: 'Device',
      platform: 'android',
      osVersion: '',
      appVersion: '1.0.0',
      model: '',
      status: DeviceStatus.trusted,
      isCurrentActive: true,
      firstSeenAt: now,
      lastSeenAt: now,
      lastLocation: 'Phnom Penh, KH',
      isRootedFlag: false,
    );
  }

  @override
  Future<bool> removeDevice({
    required String id,
    required String stepUpToken,
  }) async =>
      true;

  @override
  Future<bool> blockDevice({
    required String id,
    required String stepUpToken,
  }) async =>
      true;

  @override
  Future<int> revokeAllOtherDevices({
    required String currentDeviceId,
    required String stepUpToken,
  }) async =>
      0;

  @override
  Future<void> revokeOtherAuthSessions() async {}

  @override
  Future<List<LoginEvent>> fetchLoginActivity({
    String filter = 'all',
    int limit = 40,
  }) async =>
      const [];

  @override
  Future<LastLoginInfo?> fetchLastLoginInfo() async => null;

  @override
  Stream<RegisteredDevice> watchMyDevicesRealtime() =>
      const Stream<RegisteredDevice>.empty();
}

