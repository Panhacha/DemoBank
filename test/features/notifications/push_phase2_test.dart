import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/features/notifications/data/push_notification_service.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/push_models.dart';
import 'package:demo_bank_app/features/notifications/presentation/push_permission_screen.dart';
import 'package:demo_bank_app/features/notifications/presentation/push_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePushService extends PushNotificationService {
  _FakePushService({
    required this.initialPermission,
    this.permissionAfterRequest,
  });

  PushPermissionState initialPermission;
  final PushPermissionState? permissionAfterRequest;
  int requestCalls = 0;
  int syncCalls = 0;
  int localShowCalls = 0;

  @override
  bool get isFirebaseAvailable => false;

  @override
  Future<PushPermissionState> getPermissionState() async => initialPermission;

  @override
  Future<PushPermissionState> requestPermission() async {
    requestCalls++;
    initialPermission = permissionAfterRequest ?? PushPermissionState.authorized;
    return initialPermission;
  }

  @override
  Future<void> syncDeviceToken(PushRepository repository) async {
    syncCalls++;
  }

  @override
  Future<void> showLocalNotification(NotificationItem item) async {
    localShowCalls++;
  }
}

class _FixedLocaleNotifier extends LocaleNotifier {
  _FixedLocaleNotifier(this._locale);
  final Locale _locale;

  @override
  Locale build() => _locale;
}

void main() {
  group('Module 7 Phase 2 — Push Privacy, Channels & Payload Sanitizer', () {
    test('strips forbidden keys and hides amounts by default on lock screen', () {
      final raw = {
        'amount_formatted': r'$125.00',
        'counterparty': 'Dara',
        'account_last4': '4567',
        'pin': '123456',
        'otp': '998877',
        'card_number': '4111111111111234',
        'full_account_no': '001234567890',
        'balance_minor': 999999,
      };

      final hidden = PushPayloadSanitizer.sanitizeParams(
        raw,
        showAmountInPush: false,
      );
      expect(hidden.containsKey('pin'), isFalse);
      expect(hidden.containsKey('otp'), isFalse);
      expect(hidden.containsKey('card_number'), isFalse);
      expect(hidden.containsKey('full_account_no'), isFalse);
      expect(hidden.containsKey('balance_minor'), isFalse);
      expect(hidden.containsKey('amount_formatted'), isFalse);
      expect(hidden['account_last4'], '4567');

      final shown = PushPayloadSanitizer.sanitizeParams(
        raw,
        showAmountInPush: true,
      );
      expect(shown.containsKey('pin'), isFalse);
      expect(shown.containsKey('card_number'), isFalse);
      expect(shown['amount_formatted'], r'$125.00');
    });

    test('builds lock-screen-safe push with channel routing and deep link', () {
      final txItem = NotificationItem(
        id: 'n-tx-1',
        type: 'money_received',
        category: NotificationCategory.transaction,
        priority: NotificationPriority.normal,
        titleKey: 'notif.money_received.title',
        bodyKey: 'notif.money_received.body',
        params: const {
          'amount_formatted': r'$50.00',
          'counterparty': 'Sophea',
          'account_last4': '9988',
        },
        relatedEntityType: 'transaction',
        timestamp: DateTime.now(),
      );

      final lockedPush = PushPayloadSanitizer.fromNotificationItem(
        txItem,
        localeCode: 'en',
        showAmountInPush: false,
      );
      expect(lockedPush.channel.id, NotificationChannelCatalog.transactions.id);
      expect(lockedPush.channel.isHighImportance, isFalse);
      expect(lockedPush.body, isNot(contains(r'$50.00')));
      expect(lockedPush.body, contains('9988'));
      expect(
        PushPayloadSanitizer.extractRouteFromPayload(lockedPush.payloadJson),
        AppRoutes.history,
      );

      final secItem = NotificationItem(
        id: 'n-sec-1',
        type: 'suspicious_activity',
        category: NotificationCategory.security,
        priority: NotificationPriority.critical,
        titleKey: 'notif.suspicious_activity.title',
        bodyKey: 'notif.suspicious_activity.body',
        relatedEntityType: 'security',
        timestamp: DateTime.now(),
      );

      final secPush = PushPayloadSanitizer.fromNotificationItem(
        secItem,
        localeCode: 'en',
        showAmountInPush: false,
      );
      expect(secPush.channel.id, NotificationChannelCatalog.security.id);
      expect(secPush.channel.isHighImportance, isTrue);
      expect(secPush.channel.iosCategoryId, 'SECURITY_CATEGORY');
    });

    test('parses FCM remote data map and protects against leaked PAN in fallback', () {
      final item = PushPayloadSanitizer.parseFcmData(
        {
          'notification_id': 'remote-42',
          'type': 'card_frozen',
          'category': 'security',
          'priority': 'critical',
          'related_entity_type': 'card',
          'safe_params': '{"card_last4":"3344"}',
        },
        fallbackTitle: 'Card 4111 1111 1111 3344 Alert',
        fallbackBody: 'OTP: 123456 used',
      );

      final safe = PushPayloadSanitizer.fromNotificationItem(
        item,
        localeCode: 'en',
        showAmountInPush: false,
      );
      expect(safe.title, isNot(contains('4111')));
      expect(safe.body, isNot(contains('123456')));
      expect(safe.deepLinkRoute, AppRoutes.cards);
    });
  });

  group('Module 7 Phase 2 — PushPermissionScreen UI', () {
    testWidgets(
      'shows friendly Khmer pre-permission screen and enables push on tap',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fakeService = _FakePushService(
          initialPermission: PushPermissionState.notDetermined,
          permissionAfterRequest: PushPermissionState.authorized,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              pushNotificationServiceProvider.overrideWithValue(fakeService),
              localeProvider.overrideWith(
                () => _FixedLocaleNotifier(const Locale('km')),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const PushPermissionScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ទទួលដំណឹងភ្លាមៗអំពីគណនីរបស់អ្នក'), findsOneWidget);
        expect(find.text('ឯកជនភាពលើ Lock Screen'), findsOneWidget);

        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pumpAndSettle();
        await tester.tap(find.text('អនុញ្ញាតការជូនដំណឹង'));
        await tester.pumpAndSettle();

        expect(fakeService.requestCalls, 1);
        expect(fakeService.syncCalls, 1);
        expect(find.text('ការជូនដំណឹង Push កំពុងដំណើរការ'), findsOneWidget);
      },
    );

    testWidgets(
      'handles denied state with System Settings instructions dialog',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fakeService = _FakePushService(
          initialPermission: PushPermissionState.denied,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              pushNotificationServiceProvider.overrideWithValue(fakeService),
              localeProvider.overrideWith(
                () => _FixedLocaleNotifier(const Locale('en')),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const PushPermissionScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Notifications are blocked'), findsOneWidget);

        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pumpAndSettle();
        await tester.tap(find.text('How to enable in System Settings'));
        await tester.pumpAndSettle();

        expect(find.text('Open System Settings'), findsOneWidget);
      },
    );
  });
}

