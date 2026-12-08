import 'dart:async';

import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_deep_link.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/push_models.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

const String _kDeviceIdStorageKey = 'demo_bank_push_device_id';
const String _kDefaultTimezone = 'Asia/Phnom_Penh';

/// Top-level FCM background isolate handler (required by `firebase_messaging`).
///
/// Must stay top-level with `@pragma('vm:entry-point')`. Never logs tokens or
/// sensitive financial data.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
    // If FCM sent a notification payload, Android system tray displays it automatically.
    // For data-only background pushes, render a lock-screen-safe local notification.
    if (message.notification == null && message.data.isNotEmpty) {
      final bgService = PushNotificationService();
      bgService._initTimezone();
      await bgService._initLocalNotifications();
      final item = PushPayloadSanitizer.parseFcmData(message.data);
      await bgService.showLocalNotification(item);
    }
  } catch (_) {
    // Firebase may not be configured in local/demo builds.
  }
}

/// Central Push & Local Notification coordinator (Module 7 Phase 2).
///
/// Handles:
/// - Timezone initialization (`Asia/Phnom_Penh`)
/// - Graceful Firebase initialization (never crashes if `google-services.json` is absent)
/// - Android notification channels (`Transactions`, `Security` [high], `Reminders`, `Promotions`)
/// - iOS notification categories
/// - Foreground (local notification + in-app stream), Background, and Terminated tap deep linking
/// - FCM token registration, refresh, and logout unregistration
class PushNotificationService {
  PushNotificationService({
    FlutterLocalNotificationsPlugin? localNotifications,
    SecureStorageService? secureStorage,
  })  : _localNotifications =
            localNotifications ?? FlutterLocalNotificationsPlugin(),
        _secureStorage = secureStorage ?? FlutterSecureStorageService();

  final FlutterLocalNotificationsPlugin _localNotifications;
  final SecureStorageService _secureStorage;

  final StreamController<NotificationItem> _foregroundItemsController =
      StreamController<NotificationItem>.broadcast();
  final StreamController<String> _deepLinkRouteController =
      StreamController<String>.broadcast();

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;
  StreamSubscription<String>? _onTokenRefreshSub;

  bool _initialized = false;
  bool _firebaseAvailable = false;
  String? _pendingInitialRoute;
  String? _activeFcmToken;
  String _localeCode = 'km';
  bool _showAmountInPush = false;

  bool get isInitialized => _initialized;
  bool get isFirebaseAvailable => _firebaseAvailable;
  Stream<NotificationItem> get foregroundItems =>
      _foregroundItemsController.stream;
  Stream<String> get deepLinkRoutes => _deepLinkRouteController.stream;

  /// Updates active rendering locale and lock-screen amount privacy flag.
  void updatePreferences({
    String? localeCode,
    bool? showAmountInPush,
  }) {
    if (localeCode != null && localeCode.isNotEmpty) {
      _localeCode = localeCode;
    }
    if (showAmountInPush != null) {
      _showAmountInPush = showAmountInPush;
    }
  }

  /// Consumes a deep link captured when the app was launched from a terminated push.
  String? consumePendingInitialRoute() {
    final route = _pendingInitialRoute;
    _pendingInitialRoute = null;
    return route;
  }

  /// Safe one-time initialization called from `main()`.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    _initTimezone();
    await _initLocalNotifications();
    await _initFirebaseSafely();
  }

  void _initTimezone() {
    try {
      tz_data.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation(_kDefaultTimezone));
    } catch (_) {
      // Safe fallback in environments without full tz database.
    }
  }

  Future<void> _initLocalNotifications() async {
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');

      final darwinCategories = NotificationChannelCatalog.all
          .map(
            (spec) => DarwinNotificationCategory(
              spec.iosCategoryId,
              options: spec.isHighImportance
                  ? <DarwinNotificationCategoryOption>{
                      DarwinNotificationCategoryOption.hiddenPreviewShowTitle,
                    }
                  : <DarwinNotificationCategoryOption>{},
            ),
          )
          .toList(growable: false);

      final darwinInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        notificationCategories: darwinCategories,
      );

      final initSettings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
      );

      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: _handleLocalNotificationTap,
      );

      // Register Android notification channels per category
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        for (final spec in NotificationChannelCatalog.all) {
          await androidPlugin.createNotificationChannel(
            AndroidNotificationChannel(
              spec.id,
              spec.nameEn,
              description: spec.descriptionEn,
              importance: spec.isHighImportance
                  ? Importance.max
                  : Importance.high,
              playSound: true,
              enableVibration: true,
            ),
          );
        }
      }

      // Check if app was launched by tapping a local notification while terminated
      final launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        final route = PushPayloadSanitizer.extractRouteFromPayload(
          launchDetails?.notificationResponse?.payload,
        );
        if (route != null) {
          _pendingInitialRoute = route;
        }
      }
    } catch (_) {
      // Never block app startup on unsupported desktop/test platforms.
    }
  }

  Future<void> _initFirebaseSafely() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS &&
            defaultTargetPlatform != TargetPlatform.macOS)) {
      _firebaseAvailable = false;
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _firebaseAvailable = true;

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      // Ensure iOS foreground presentation doesn't leak duplicate raw alerts
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: true,
      );

      // 1. Foreground messages -> lock-screen-safe local notification + in-app banner
      _onMessageSub = FirebaseMessaging.onMessage.listen((message) async {
        final item = PushPayloadSanitizer.parseFcmData(
          message.data,
          fallbackTitle: message.notification?.title,
          fallbackBody: message.notification?.body,
        );
        if (!_foregroundItemsController.isClosed) {
          _foregroundItemsController.add(item);
        }
        await showLocalNotification(item);
      });

      // 2. Background tap -> deep-link directly to target screen
      _onMessageOpenedSub =
          FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final item = PushPayloadSanitizer.parseFcmData(
          message.data,
          fallbackTitle: message.notification?.title,
          fallbackBody: message.notification?.body,
        );
        final route = NotificationDeepLink.resolveRoute(item);
        if (!_deepLinkRouteController.isClosed) {
          _deepLinkRouteController.add(route);
        }
      });

      // 3. Terminated launch tap -> queue route for post-auth navigation
      final initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        final item = PushPayloadSanitizer.parseFcmData(
          initialMessage.data,
          fallbackTitle: initialMessage.notification?.title,
          fallbackBody: initialMessage.notification?.body,
        );
        _pendingInitialRoute = NotificationDeepLink.resolveRoute(item);
      }
    } catch (_) {
      // Firebase config files (google-services.json / GoogleService-Info.plist)
      // may not be added yet. App continues smoothly with in-app/local alerts.
      _firebaseAvailable = false;
    }
  }

  void _handleLocalNotificationTap(NotificationResponse response) {
    final route = PushPayloadSanitizer.extractRouteFromPayload(response.payload);
    if (route != null && !_deepLinkRouteController.isClosed) {
      _deepLinkRouteController.add(route);
    }
  }

  /// Checks current OS-level notification permission without prompting.
  Future<PushPermissionState> getPermissionState() async {
    if (kIsWeb) return PushPermissionState.unsupported;

    if (_firebaseAvailable) {
      try {
        final settings =
            await FirebaseMessaging.instance.getNotificationSettings();
        return _mapAuthorizationStatus(settings.authorizationStatus);
      } catch (_) {}
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final enabled = await androidPlugin?.areNotificationsEnabled();
        if (enabled == true) return PushPermissionState.authorized;
        if (enabled == false) return PushPermissionState.notDetermined;
      } catch (_) {}
    }

    return PushPermissionState.notDetermined;
  }

  /// Requests OS notification permission (call only after showing Khmer pre-permission UI).
  Future<PushPermissionState> requestPermission() async {
    if (kIsWeb) return PushPermissionState.unsupported;

    if (_firebaseAvailable) {
      try {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );
        return _mapAuthorizationStatus(settings.authorizationStatus);
      } catch (_) {}
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final granted = await androidPlugin?.requestNotificationsPermission();
        if (granted == true) return PushPermissionState.authorized;
        if (granted == false) return PushPermissionState.denied;
      } catch (_) {}
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final iosPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>();
        final granted = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        if (granted == true) return PushPermissionState.authorized;
        if (granted == false) return PushPermissionState.denied;
      } catch (_) {}
    }

    return PushPermissionState.denied;
  }

  PushPermissionState _mapAuthorizationStatus(AuthorizationStatus status) {
    return switch (status) {
      AuthorizationStatus.authorized => PushPermissionState.authorized,
      AuthorizationStatus.provisional => PushPermissionState.provisional,
      AuthorizationStatus.denied ||
      AuthorizationStatus.deniedPermanently =>
        PushPermissionState.denied,
      AuthorizationStatus.notDetermined => PushPermissionState.notDetermined,
    };
  }

  /// Stable per-install device identifier stored securely on device.
  Future<String> getOrCreateDeviceId() async {
    try {
      final existing = await _secureStorage.read(_kDeviceIdStorageKey);
      if (existing != null && existing.trim().isNotEmpty) {
        return existing.trim();
      }
      final created = const Uuid().v4();
      await _secureStorage.write(_kDeviceIdStorageKey, created);
      return created;
    } catch (_) {
      return const Uuid().v4();
    }
  }

  String currentPlatformName() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.windows => 'windows',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'android',
    };
  }

  /// Registers the current FCM token with [repository] and listens for refreshes.
  Future<void> syncDeviceToken(PushRepository repository) async {
    if (!_firebaseAvailable) return;
    try {
      final deviceId = await getOrCreateDeviceId();
      final platform = currentPlatformName();

      Future<void> saveToken(String token) async {
        final trimmed = token.trim();
        if (trimmed.isEmpty) return;
        _activeFcmToken = trimmed;
        try {
          await repository.registerDeviceToken(
            deviceId: deviceId,
            fcmToken: trimmed,
            platform: platform,
            appVersion: '1.0.1+2',
          );
        } catch (_) {
          // Will retry on next app session; never log token.
        }
      }

      await _onTokenRefreshSub?.cancel();
      // Classic FCM registration tokens work directly with send_push FCM HTTP v1
      // without requiring firebase_messaging_installation_id_enabled in AndroidManifest.
      // ignore: deprecated_member_use
      _onTokenRefreshSub = FirebaseMessaging.instance.onTokenRefresh.listen(
        saveToken,
      );

      // ignore: deprecated_member_use
      final currentToken = await FirebaseMessaging.instance.getToken();
      if (currentToken != null && currentToken.isNotEmpty) {
        await saveToken(currentToken);
      }
    } catch (_) {
      // Never block authentication flow on push registration errors.
    }
  }

  /// Unregisters this device's push token cleanly before sign-out.
  Future<void> unregisterOnSignOut(PushRepository repository) async {
    await _onTokenRefreshSub?.cancel();
    _onTokenRefreshSub = null;
    try {
      final deviceId = await _secureStorage.read(_kDeviceIdStorageKey);
      await repository.unregisterDeviceToken(
        deviceId: deviceId,
        fcmToken: _activeFcmToken,
      );
    } catch (_) {
      // Best-effort cleanup on logout.
    } finally {
      _activeFcmToken = null;
    }
  }

  /// Displays a lock-screen-safe local notification using the matching channel.
  Future<void> showLocalNotification(NotificationItem item) async {
    try {
      final safe = PushPayloadSanitizer.fromNotificationItem(
        item,
        localeCode: _localeCode,
        showAmountInPush: _showAmountInPush,
      );

      final androidDetails = AndroidNotificationDetails(
        safe.channel.id,
        safe.channel.nameEn,
        channelDescription: safe.channel.descriptionEn,
        importance: Importance.max,
        priority: Priority.high,
        visibility: NotificationVisibility.public,
      );

      final darwinDetails = DarwinNotificationDetails(
        categoryIdentifier: safe.channel.iosCategoryId,
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      await _localNotifications.show(
        id: item.id.hashCode & 0x7fffffff,
        title: safe.title,
        body: safe.body,
        notificationDetails: NotificationDetails(
          android: androidDetails,
          iOS: darwinDetails,
          macOS: darwinDetails,
        ),
        payload: safe.payloadJson,
      );
    } catch (_) {
      // Safe no-op on unsupported desktop/test runners.
    }
  }

  Future<void> dispose() async {
    await _onMessageSub?.cancel();
    await _onMessageOpenedSub?.cancel();
    await _onTokenRefreshSub?.cancel();
    if (!_foregroundItemsController.isClosed) {
      await _foregroundItemsController.close();
    }
    if (!_deepLinkRouteController.isClosed) {
      await _deepLinkRouteController.close();
    }
  }
}

