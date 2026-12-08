import 'dart:async';

import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/security/domain/device_models.dart';
import 'package:demo_bank_app/features/security/domain/device_repository.dart';
import 'package:demo_bank_app/features/security/presentation/device_providers.dart';
import 'package:demo_bank_app/features/security/presentation/devices_screen.dart';
import 'package:demo_bank_app/features/security/presentation/login_activity_screen.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemorySecureStorage implements SecureStorageService {
  final Map<String, String> _data = {'demo_bank_push_device_id': 'device-A'};

  @override
  Future<void> delete(String key) async => _data.remove(key);

  @override
  Future<bool> isBiometricEnabled() async => false;

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> setBiometricEnabled(bool enabled) async {}

  @override
  Future<void> write(String key, String value) async => _data[key] = value;
}

class _TrackingAuthController extends AuthController {
  int signOutCalls = 0;

  @override
  Future<AuthStateSnapshot> build() async => AuthStateSnapshot(
        status: AuthFlowStatus.authenticated,
        profile: UserProfile(
          id: 'u-dev-1',
          fullName: 'Vanna Meas',
          phone: '+85512345678',
          hasPin: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

  @override
  Future<void> signOut() async {
    signOutCalls++;
    state = const AsyncData(AuthStateSnapshot.unauthenticated());
  }
}

class _FakeDeviceRepository implements DeviceRepository {
  _FakeDeviceRepository({
    this.devices = const [],
    this.events = const [],
  });

  final List<RegisteredDevice> devices;
  final List<LoginEvent> events;
  final StreamController<RegisteredDevice> _realtime =
      StreamController<RegisteredDevice>.broadcast();

  void emitRealtimeDeviceUpdate(RegisteredDevice dev) {
    _realtime.add(dev);
  }

  Future<void> dispose() async => _realtime.close();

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
        id: 'row-$deviceId',
        deviceId: deviceId,
        name: name,
        platform: platform,
        osVersion: osVersion,
        appVersion: appVersion,
        model: model,
        status: DeviceStatus.trusted,
        isCurrentActive: true,
        activeSessionNonce: 'nonce-A-1',
        firstSeenAt: now,
        lastSeenAt: now,
        lastLocation: coarseLocation,
        isRootedFlag: isRooted,
      ),
      sessionNonce: 'nonce-A-1',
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
  Future<List<RegisteredDevice>> fetchMyDevices() async => devices;

  @override
  Future<RegisteredDevice> trustDevice({
    required String deviceId,
    required String stepUpToken,
  }) async =>
      devices.first;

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
      1;

  @override
  Future<void> revokeOtherAuthSessions() async {}

  @override
  Future<List<LoginEvent>> fetchLoginActivity({
    String filter = 'all',
    int limit = 40,
  }) async =>
      events;

  @override
  Future<LastLoginInfo?> fetchLastLoginInfo() async => null;

  @override
  Stream<RegisteredDevice> watchMyDevicesRealtime() => _realtime.stream;
}

class _FixedLocaleNotifier extends LocaleNotifier {
  _FixedLocaleNotifier(this._locale);
  final Locale _locale;

  @override
  Locale build() => _locale;
}

void main() {
  group('Module 8 Phase 3 — Strict Single-Device Policy & 24h Cooling-Off', () {
    test('forces logout when another device becomes active or this device is revoked', () {
      final now = DateTime.now();

      // Case 1: Device A itself stays active with same nonce -> NO logout
      final deviceAStillActive = RegisteredDevice(
        id: '1',
        deviceId: 'device-A',
        name: 'Samsung S24',
        platform: 'android',
        osVersion: 'Android 15',
        appVersion: '1.0.0',
        model: 'SM-S921',
        status: DeviceStatus.trusted,
        isCurrentActive: true,
        activeSessionNonce: 'nonce-1',
        firstSeenAt: now,
        lastSeenAt: now,
        lastLocation: 'Phnom Penh, KH',
        isRootedFlag: false,
      );
      expect(
        SingleDeviceSessionPolicy.shouldForceLogout(
          thisDeviceId: 'device-A',
          thisSessionNonce: 'nonce-1',
          updatedDevice: deviceAStillActive,
        ),
        isFalse,
      );

      // Case 2: Device B logs in -> Device B becomes active -> Device A MUST sign out!
      final deviceBLoggedIn = RegisteredDevice(
        id: '2',
        deviceId: 'device-B',
        name: 'iPhone 16',
        platform: 'ios',
        osVersion: 'iOS 18',
        appVersion: '1.0.0',
        model: 'iPhone17,1',
        status: DeviceStatus.pending,
        isCurrentActive: true,
        activeSessionNonce: 'nonce-2',
        firstSeenAt: now,
        lastSeenAt: now,
        lastLocation: 'Siem Reap, KH',
        isRootedFlag: false,
      );
      expect(
        SingleDeviceSessionPolicy.shouldForceLogout(
          thisDeviceId: 'device-A',
          thisSessionNonce: 'nonce-1',
          updatedDevice: deviceBLoggedIn,
        ),
        isTrue,
      );

      // Case 3: Device A row itself is revoked/blocked -> Device A MUST sign out!
      final deviceARevoked = RegisteredDevice(
        id: '1',
        deviceId: 'device-A',
        name: 'Samsung S24',
        platform: 'android',
        osVersion: 'Android 15',
        appVersion: '1.0.0',
        model: 'SM-S921',
        status: DeviceStatus.trusted,
        isCurrentActive: false,
        sessionRevokedAt: now,
        firstSeenAt: now,
        lastSeenAt: now,
        lastLocation: 'Phnom Penh, KH',
        isRootedFlag: false,
      );
      expect(
        SingleDeviceSessionPolicy.shouldForceLogout(
          thisDeviceId: 'device-A',
          thisSessionNonce: 'nonce-1',
          updatedDevice: deviceARevoked,
        ),
        isTrue,
      );
    });

    test('applies reduced 24-hour cooling-off transfer limit on newly trusted device', () {
      final now = DateTime(2026, 11, 18, 12, 0);
      final newDev = RegisteredDevice(
        id: '2',
        deviceId: 'device-B',
        name: 'New Phone',
        platform: 'android',
        osVersion: 'Android 15',
        appVersion: '1.0.0',
        model: 'Pixel',
        status: DeviceStatus.trusted,
        isCurrentActive: true,
        coolingOffUntil: now.add(const Duration(hours: 23)),
        firstSeenAt: now,
        lastSeenAt: now,
        lastLocation: 'Phnom Penh, KH',
        isRootedFlag: false,
      );

      expect(
        SingleDeviceSessionPolicy.maxTransferMinorForDevice(
          device: newDev,
          currency: 'USD',
          now: now,
        ),
        BigInt.from(20000), // $200 reduced limit during cooling-off
      );
      expect(
        SingleDeviceSessionPolicy.maxTransferMinorForDevice(
          device: newDev,
          currency: 'USD',
          now: now.add(const Duration(hours: 25)),
        ),
        BigInt.from(500000), // $5,000 normal limit after cooling-off
      );
    });

    test('Realtime kick-out immediately forces sign-out and sets kickedOutNoticeProvider', () async {
      final repo = _FakeDeviceRepository();
      final authCtrl = _TrackingAuthController();
      addTearDown(repo.dispose);

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authCtrl),
          secureStorageProvider.overrideWithValue(_InMemorySecureStorage()),
          deviceRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      // Ensure auth controller resolves and single-device guard starts
      await container.read(authControllerProvider.future);
      container.read(singleDeviceSessionGuardProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Simulate Device B signing into the same bank account!
      final now = DateTime.now();
      repo.emitRealtimeDeviceUpdate(
        RegisteredDevice(
          id: 'row-B',
          deviceId: 'device-B',
          name: 'Another Phone',
          platform: 'ios',
          osVersion: 'iOS 18',
          appVersion: '1.0.0',
          model: 'iPhone',
          status: DeviceStatus.pending,
          isCurrentActive: true,
          activeSessionNonce: 'nonce-B',
          firstSeenAt: now,
          lastSeenAt: now,
          lastLocation: 'Phnom Penh, KH',
          isRootedFlag: false,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(authCtrl.signOutCalls, 1);
      expect(
        container.read(kickedOutNoticeProvider),
        'SIGNED_IN_ON_ANOTHER_DEVICE',
      );
    });
  });

  group('Module 8 Phase 3 — DevicesScreen & LoginActivityScreen UI', () {
    testWidgets('DevicesScreen displays Single-Device banner, This device badge, and cooling-off pill', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final now = DateTime.now();
      final repo = _FakeDeviceRepository(
        devices: [
          RegisteredDevice(
            id: 'd1',
            deviceId: 'device-A',
            name: 'Galaxy S24 Ultra',
            platform: 'android',
            osVersion: 'Android 15',
            appVersion: '1.0.0',
            model: 'SM-S928',
            status: DeviceStatus.trusted,
            isCurrentActive: true,
            coolingOffUntil: now.add(const Duration(hours: 12)),
            firstSeenAt: now,
            lastSeenAt: now,
            lastLocation: 'Phnom Penh, KH',
            isRootedFlag: false,
          ),
        ],
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TrackingAuthController.new),
            secureStorageProvider.overrideWithValue(_InMemorySecureStorage()),
            deviceRepositoryProvider.overrideWithValue(repo),
            localeProvider.overrideWith(
              () => _FixedLocaleNotifier(const Locale('en')),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const DevicesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Strict Single-Device Protection Active'),
        findsOneWidget,
      );
      expect(find.text('Galaxy S24 Ultra'), findsOneWidget);
      expect(find.text('This device'), findsOneWidget);
      expect(find.text('Active Session'), findsOneWidget);
      expect(find.text(r'24h Cooling-Off ($200 limit)'), findsOneWidget);
      expect(find.text('Log out of all other devices'), findsOneWidget);
    });

    testWidgets('LoginActivityScreen displays timeline events and "Not me?" dialog', (
      tester,
    ) async {
      final repo = _FakeDeviceRepository(
        events: [
          LoginEvent(
            id: 'ev-1',
            deviceId: 'device-B',
            deviceName: 'Unknown iPhone',
            eventType: 'device_added',
            coarseLocation: 'Siem Reap, KH',
            success: true,
            riskScore: 45,
            createdAt: DateTime.now(),
          ),
        ],
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TrackingAuthController.new),
            secureStorageProvider.overrideWithValue(_InMemorySecureStorage()),
            deviceRepositoryProvider.overrideWithValue(repo),
            localeProvider.overrideWith(
              () => _FixedLocaleNotifier(const Locale('en')),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const LoginActivityScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('New Device Login'), findsOneWidget);
      expect(find.textContaining('Unknown iPhone'), findsOneWidget);

      await tester.tap(find.text('Not me?'));
      await tester.pumpAndSettle();
      expect(find.text('Unrecognized Activity?'), findsOneWidget);
    });
  });
}

