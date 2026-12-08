import 'dart:async';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/notifications/presentation/push_providers.dart';
import 'package:demo_bank_app/features/security/data/supabase_device_repository.dart';
import 'package:demo_bank_app/features/security/domain/device_models.dart';
import 'package:demo_bank_app/features/security/domain/device_repository.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/updates/data/app_update_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final deviceRepositoryProvider = Provider<DeviceRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseDeviceRepository(Supabase.instance.client);
  }
  return const EmptyDeviceRepository();
});

/// Stores a notice displayed on LoginScreen when THIS device was automatically
/// signed out because the account was signed in on another device (1 account = 1 device).
final kickedOutNoticeProvider =
    NotifierProvider<KickedOutNoticeNotifier, String?>(
  KickedOutNoticeNotifier.new,
);

class KickedOutNoticeNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setReason(String reasonCode) => state = reasonCode;
  void clear() => state = null;
}

/// Active device ID for the current installation.
final currentDeviceIdProvider = FutureProvider<String>((ref) {
  return ref.watch(pushNotificationServiceProvider).getOrCreateDeviceId();
});

/// Devices list provider for DevicesScreen.
final myDevicesProvider =
    AsyncNotifierProvider<MyDevicesNotifier, List<RegisteredDevice>>(
  MyDevicesNotifier.new,
  retry: (retryCount, error) => null,
);

class MyDevicesNotifier extends AsyncNotifier<List<RegisteredDevice>> {
  @override
  Future<List<RegisteredDevice>> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    if (authStatus != AuthFlowStatus.authenticated) return const [];
    return ref.watch(deviceRepositoryProvider).fetchMyDevices();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(deviceRepositoryProvider).fetchMyDevices(),
    );
  }
}

final loginActivityFilterProvider =
    NotifierProvider<LoginActivityFilterNotifier, String>(
  LoginActivityFilterNotifier.new,
);

class LoginActivityFilterNotifier extends Notifier<String> {
  @override
  String build() => 'all';

  void setFilter(String filter) => state = filter;
}

final loginActivityProvider =
    AsyncNotifierProvider<LoginActivityNotifier, List<LoginEvent>>(
  LoginActivityNotifier.new,
  retry: (retryCount, error) => null,
);

class LoginActivityNotifier extends AsyncNotifier<List<LoginEvent>> {
  @override
  Future<List<LoginEvent>> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    final filter = ref.watch(loginActivityFilterProvider);
    if (authStatus != AuthFlowStatus.authenticated) return const [];
    return ref.watch(deviceRepositoryProvider).fetchLoginActivity(
          filter: filter,
        );
  }

  Future<void> refresh() async {
    final filter = ref.read(loginActivityFilterProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(deviceRepositoryProvider).fetchLoginActivity(
            filter: filter,
          ),
    );
  }
}

final lastLoginInfoProvider = FutureProvider<LastLoginInfo?>((ref) async {
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );
  if (authStatus != AuthFlowStatus.authenticated) return null;
  return ref.watch(deviceRepositoryProvider).fetchLastLoginInfo();
});

/// STRICT SINGLE-ACTIVE-DEVICE ENFORCER (1 Account = 1 Active Device at a Time).
///
/// 1. Registers this device on login -> server atomically revokes any other active device.
/// 2. Subscribes to Supabase Realtime on `public.devices`: the instant another device
///    logs in (or blocks/removes this device), forces immediate sign-out here!
/// 3. Exposes `verifyNow()` called on `AppLifecycleState.resumed` so even an offline
///    device is signed out the moment it returns online.
final singleDeviceSessionGuardProvider =
    NotifierProvider<SingleDeviceSessionGuard, String?>(
  SingleDeviceSessionGuard.new,
);

class SingleDeviceSessionGuard extends Notifier<String?> {
  String? _registeredDeviceId;
  bool _forcingLogout = false;

  @override
  String? build() {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    final repo = ref.watch(deviceRepositoryProvider);

    if (authStatus != AuthFlowStatus.authenticated) {
      _registeredDeviceId = null;
      _forcingLogout = false;
      return null;
    }

    final sub = repo.watchMyDevicesRealtime().listen((updatedDevice) {
      final devId = _registeredDeviceId;
      if (devId == null || _forcingLogout) return;
      final mustKick = SingleDeviceSessionPolicy.shouldForceLogout(
        thisDeviceId: devId,
        thisSessionNonce: state,
        updatedDevice: updatedDevice,
      );
      if (mustKick) {
        final reason = updatedDevice.status == DeviceStatus.blocked
            ? 'DEVICE_BLOCKED'
            : (updatedDevice.status == DeviceStatus.removed
                ? 'DEVICE_REMOVED'
                : 'SIGNED_IN_ON_ANOTHER_DEVICE');
        unawaited(_forceSignOut(reason));
      }
    });
    ref.onDispose(sub.cancel);

    Future.microtask(_registerOnLogin);
    return null;
  }

  Future<void> _registerOnLogin() async {
    try {
      final pushService = ref.read(pushNotificationServiceProvider);
      final devSec = ref.read(deviceSecurityServiceProvider);
      final repo = ref.read(deviceRepositoryProvider);

      final deviceId = await pushService.getOrCreateDeviceId();
      final meta = await devSec.readDeviceSummary();
      final rooted = await devSec.isDeviceRootedOrJailbroken();
      var appVersion = '1.0.4+5';
      try {
        final ver = await ref.read(appUpdateRepositoryProvider).getInstalledVersion();
        appVersion = '${ver.versionName}+${ver.buildNumber}';
      } catch (_) {}

      final realName = meta['name']?.isNotEmpty == true
          ? meta['name']!
          : (meta['model']?.isNotEmpty == true
              ? meta['model']!
              : 'Demo Bank Device');

      final result = await repo.registerCurrentDevice(
        deviceId: deviceId,
        name: realName,
        platform: meta['platform'] ?? 'android',
        osVersion: meta['os_version'] ?? '',
        model: meta['model'] ?? '',
        appVersion: appVersion,
        isRooted: rooted,
      );

      _registeredDeviceId = deviceId;
      state = result.sessionNonce;
      ref.invalidate(myDevicesProvider);
      ref.invalidate(lastLoginInfoProvider);
    } catch (e) {
      if (e.toString().toUpperCase().contains('DEVICE_BLOCKED')) {
        await _forceSignOut('DEVICE_BLOCKED');
      }
    }
  }

  /// Re-verifies active ownership on app resume (catches offline kick-outs!).
  Future<void> verifyNow() async {
    final authStatus = ref.read(authControllerProvider).asData?.value.status;
    if (authStatus != AuthFlowStatus.authenticated) return;
    final devId = _registeredDeviceId;
    if (devId == null) {
      await _registerOnLogin();
      return;
    }
    if (_forcingLogout) return;

    final check = await ref.read(deviceRepositoryProvider).verifyActiveSession(
          deviceId: devId,
          sessionNonce: state,
        );
    if (!check.valid) {
      await _forceSignOut(check.reason ?? 'SIGNED_IN_ON_ANOTHER_DEVICE');
    }
  }

  Future<void> _forceSignOut(String reason) async {
    if (_forcingLogout) return;
    _forcingLogout = true;
    ref.read(kickedOutNoticeProvider.notifier).setReason(reason);
    await ref.read(authControllerProvider.notifier).signOut();
  }
}

