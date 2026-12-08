import 'dart:async';

import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_deep_link.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_failure.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_gateways.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_repository.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_template_renderer.dart';
import 'package:demo_bank_app/features/notifications/presentation/in_app_notification_overlay.dart';
import 'package:demo_bank_app/features/notifications/presentation/notification_center_screen.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeAuthenticatedController extends AuthController {
  @override
  Future<AuthStateSnapshot> build() async => AuthStateSnapshot(
        status: AuthFlowStatus.authenticated,
        profile: UserProfile(
          id: 'user-1',
          fullName: 'Test User',
          phone: '+85512345678',
          hasPin: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
}

class _FakeNotificationRepository implements NotificationRepository {
  _FakeNotificationRepository({
    List<NotificationItem>? initialItems,
    this.errorToThrow,
  }) : _items = List<NotificationItem>.from(initialItems ?? const []);

  final List<NotificationItem> _items;
  final NotificationFailure? errorToThrow;
  final Set<String> _hiddenIds = {};
  final List<String> markedReadIds = [];
  final StreamController<NotificationRealtimeEvent> _realtime =
      StreamController<NotificationRealtimeEvent>.broadcast();

  void emitInsert(NotificationItem item) {
    _items.insert(0, item);
    _realtime.add(
      NotificationRealtimeEvent(
        type: NotificationRealtimeEventType.inserted,
        item: item,
      ),
    );
  }

  Future<void> dispose() async {
    await _realtime.close();
  }

  @override
  Future<List<NotificationItem>> fetchPage({
    NotificationCategory? category,
    int limit = 20,
    DateTime? beforeCreatedAt,
    String? beforeId,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    final visible = _items
        .where((n) => !_hiddenIds.contains(n.id))
        .where((n) => category == null || n.category == category)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final filtered = beforeCreatedAt == null
        ? visible
        : visible
            .where((n) => n.createdAt.isBefore(beforeCreatedAt))
            .toList();
    return filtered.take(limit).toList(growable: false);
  }

  @override
  Future<int> getUnreadCount() async {
    if (errorToThrow != null) throw errorToThrow!;
    return _items
        .where((n) => !_hiddenIds.contains(n.id) && !n.isRead)
        .length;
  }

  @override
  Future<int> markRead(List<String> ids) async {
    markedReadIds.addAll(ids);
    var count = 0;
    for (var i = 0; i < _items.length; i++) {
      if (ids.contains(_items[i].id) && !_items[i].isRead) {
        _items[i] = _items[i].copyWith(isRead: true, readAt: DateTime.now());
        count++;
      }
    }
    return count;
  }

  @override
  Future<int> markAllRead({NotificationCategory? category}) async {
    var count = 0;
    for (var i = 0; i < _items.length; i++) {
      if (!_items[i].isRead &&
          (category == null || _items[i].category == category)) {
        _items[i] = _items[i].copyWith(isRead: true, readAt: DateTime.now());
        count++;
      }
    }
    return count;
  }

  @override
  Future<bool> hideNotification(String id) async {
    final idx = _items.indexWhere((n) => n.id == id);
    if (idx < 0) return false;
    if (_items[idx].category.isSecurity) {
      throw const NotificationFailure(
        NotificationFailureCode.securityCannotBeDeleted,
      );
    }
    _hiddenIds.add(id);
    return true;
  }

  @override
  Stream<NotificationRealtimeEvent> watchNotifications() => _realtime.stream;
}

class _FixedLocaleNotifier extends LocaleNotifier {
  _FixedLocaleNotifier(this._locale);
  final Locale _locale;

  @override
  Locale build() => _locale;
}

void main() {
  group('Module 7 Phase 1 — Template Renderer, Privacy, Deep Links & Gateways', () {
    test('renders Khmer & English templates and masks amounts when requested', () {
      const params = {
        'amount_formatted': r'$45.00',
        'counterparty': 'Sokha',
        'account_last4': '1234',
      };

      final titleEn = NotificationTemplateRenderer.renderTitle(
        titleKey: 'notif.money_received.title',
        localeCode: 'en',
      );
      final bodyEn = NotificationTemplateRenderer.renderBody(
        bodyKey: 'notif.money_received.body',
        params: params,
        localeCode: 'en',
      );
      final maskedEn = NotificationTemplateRenderer.renderBody(
        bodyKey: 'notif.money_received.body',
        params: params,
        localeCode: 'en',
        maskAmount: true,
      );

      expect(titleEn, 'Money Received');
      expect(bodyEn, contains(r'$45.00'));
      expect(bodyEn, contains('1234'));
      expect(maskedEn, isNot(contains(r'$45.00')));
      expect(maskedEn, contains('1234'));

      final titleKm = NotificationTemplateRenderer.renderTitle(
        titleKey: 'notif.money_received.title',
        localeCode: 'km',
      );
      final bodyKm = NotificationTemplateRenderer.renderBody(
        bodyKey: 'notif.money_received.body',
        params: params,
        localeCode: 'km',
      );
      expect(titleKm, 'ទទួលបានប្រាក់');
      expect(bodyKm, contains('1234'));
    });

    test('sensitive data detector flags PANs and PIN/OTP strings', () {
      expect(
        NotificationTemplateRenderer.containsSensitiveData(
          'Card ending 1234 was frozen',
        ),
        isFalse,
      );
      expect(
        NotificationTemplateRenderer.containsSensitiveData(
          'Card 4111 1111 1111 1234 charged',
        ),
        isTrue,
      );
      expect(
        NotificationTemplateRenderer.containsSensitiveData('Your OTP: 482910'),
        isTrue,
      );
    });

    test('resolves deep links by related entity and type', () {
      final goalNotif = NotificationItem(
        id: 'n1',
        type: 'goal_completed',
        category: NotificationCategory.transaction,
        relatedEntityType: 'savings_goal',
        relatedEntityId: 'goal-99',
        timestamp: DateTime.now(),
      );
      expect(
        NotificationDeepLink.resolveRoute(goalNotif),
        AppRoutes.savingsGoalDetailPath('goal-99'),
      );

      final secNotif = NotificationItem(
        id: 'n2',
        type: 'card_frozen',
        category: NotificationCategory.security,
        relatedEntityType: 'card',
        timestamp: DateTime.now(),
      );
      expect(NotificationDeepLink.resolveRoute(secNotif), AppRoutes.cards);

      final lowBalNotif = NotificationItem(
        id: 'n3',
        type: 'low_balance',
        category: NotificationCategory.reminder,
        timestamp: DateTime.now(),
      );
      expect(
        NotificationDeepLink.resolveRoute(lowBalNotif),
        AppRoutes.transfer,
      );
    });

    test('SMS and Email gateways are explicitly marked as MOCK', () async {
      final sms = MockSmsGateway();
      final email = MockEmailGateway();
      expect(sms.isMock, isTrue);
      expect(email.isMock, isTrue);

      final r1 = await sms.sendSms(
        maskedRecipient: '***5678',
        safeBody: 'Account ending 1234 alert',
      );
      final r2 = await email.sendEmail(
        maskedRecipient: 'te***@demo.local',
        subject: 'Alert',
        safeBody: 'Safe message',
      );
      expect(r1.isMock, isTrue);
      expect(r2.isMock, isTrue);
    });
  });

  group('Module 7 Phase 1 — NotificationCenterScreen & Realtime UI', () {
    testWidgets(
      'groups by Today/Yesterday/Earlier, filters by category, protects security on swipe, and deep links on tap',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final now = DateTime.now();
        final repo = _FakeNotificationRepository(
          initialItems: [
            NotificationItem(
              id: 'tx-today',
              type: 'money_received',
              category: NotificationCategory.transaction,
              titleKey: 'notif.money_received.title',
              bodyKey: 'notif.money_received.body',
              params: const {
                'amount_formatted': r'$25.00',
                'counterparty': 'Dara',
                'account_last4': '8899',
              },
              relatedEntityType: 'transaction',
              isRead: false,
              timestamp: now.subtract(const Duration(minutes: 10)),
            ),
            NotificationItem(
              id: 'sec-yesterday',
              type: 'new_device_login',
              category: NotificationCategory.security,
              priority: NotificationPriority.critical,
              titleKey: 'notif.new_device_login.title',
              bodyKey: 'notif.new_device_login.body',
              relatedEntityType: 'security',
              isRead: false,
              timestamp: now.subtract(const Duration(days: 1)),
            ),
            NotificationItem(
              id: 'rem-earlier',
              type: 'bill_reminder',
              category: NotificationCategory.reminder,
              titleKey: 'notif.bill_reminder.title',
              bodyKey: 'notif.bill_reminder.body',
              params: const {'biller_name': 'EDC', 'days_before': 2},
              relatedEntityType: 'bill_reminder',
              isRead: true,
              timestamp: now.subtract(const Duration(days: 5)),
            ),
          ],
        );
        addTearDown(repo.dispose);

        final router = GoRouter(
          initialLocation: AppRoutes.notifications,
          routes: [
            GoRoute(
              path: AppRoutes.notifications,
              builder: (_, _) => const NotificationCenterScreen(),
            ),
            GoRoute(
              path: AppRoutes.history,
              builder: (_, _) => const Scaffold(body: Text('History Target')),
            ),
            GoRoute(
              path: AppRoutes.settings,
              builder: (_, _) => const Scaffold(body: Text('Settings Target')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider
                  .overrideWith(_FakeAuthenticatedController.new),
              notificationRepositoryProvider.overrideWithValue(repo),
              localeProvider.overrideWith(
                () => _FixedLocaleNotifier(const Locale('en')),
              ),
            ],
            child: MaterialApp.router(
              theme: AppTheme.dark,
              routerConfig: router,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Grouped sections visible
        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('Earlier'), findsOneWidget);
        expect(find.text('Money Received'), findsOneWidget);
        expect(find.text('New Device Login'), findsOneWidget);
        expect(find.text('Bill Due Reminder'), findsOneWidget);

        // Filter to Security only
        await tester.tap(find.text('Security'));
        await tester.pumpAndSettle();
        expect(find.text('New Device Login'), findsOneWidget);
        expect(find.text('Money Received'), findsNothing);

        // Attempt to swipe-delete security notification -> blocked!
        await tester.drag(
          find.byKey(const ValueKey('notif-dismiss-sec-yesterday')),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('New Device Login'), findsOneWidget);
        expect(
          find.text('Security alerts cannot be hidden or deleted.'),
          findsOneWidget,
        );

        // Switch back to All, tap Money Received -> marks read & deep-links to /history
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Money Received'));
        await tester.pumpAndSettle();

        expect(repo.markedReadIds, contains('tx-today'));
        expect(find.text('History Target'), findsOneWidget);
      },
    );

    testWidgets('shows Offline state with Retry button on network error', (
      tester,
    ) async {
      final repo = _FakeNotificationRepository(
        errorToThrow: const NotificationFailure(NotificationFailureCode.network),
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider
                .overrideWith(_FakeAuthenticatedController.new),
            notificationRepositoryProvider.overrideWithValue(repo),
            localeProvider.overrideWith(
              () => _FixedLocaleNotifier(const Locale('en')),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const NotificationCenterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('You are offline'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets(
      'InAppNotificationOverlay shows localized floating banner when alert is triggered',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            localeProvider.overrideWith(
              () => _FixedLocaleNotifier(const Locale('en')),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: InAppNotificationOverlay(
                child: Scaffold(body: Text('Main Content')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(inAppAlertProvider.notifier).trigger(
              NotificationItem(
                id: 'floating-1',
                type: 'money_received',
                titleKey: 'notif.money_received.title',
                bodyKey: 'notif.money_received.body',
                params: const {
                  'amount_formatted': r'$50.00',
                  'counterparty': 'Vanna',
                  'account_last4': '4321',
                },
                timestamp: DateTime.now(),
              ),
            );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Money Received'), findsOneWidget);
        expect(find.textContaining(r'$50.00'), findsOneWidget);
      },
    );
  });
}
