import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/alert_rule.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_deep_link.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_failure.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/alert_rules_providers.dart';
import 'package:demo_bank_app/features/notifications/presentation/alert_rules_screen.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthController extends AuthController {
  @override
  Future<AuthStateSnapshot> build() async => AuthStateSnapshot(
        status: AuthFlowStatus.authenticated,
        profile: UserProfile(
          id: 'u-1',
          fullName: 'Demo User',
          phone: '+85512345678',
          hasPin: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
}

class _FakeAccountsNotifier extends AccountsNotifier {
  _FakeAccountsNotifier(this._accounts);
  final List<BankAccount> _accounts;

  @override
  Future<List<BankAccount>> build() async => _accounts;
}

class _FakeAlertRuleRepository implements AlertRuleRepository {
  _FakeAlertRuleRepository({this.errorToThrow});

  final NotificationFailure? errorToThrow;
  final List<AlertRule> savedRules = [];

  @override
  Future<List<AlertRule>> fetchRules() async {
    if (errorToThrow != null) throw errorToThrow!;
    return [...savedRules];
  }

  @override
  Future<AlertRule> upsertRule({
    required AlertRuleType type,
    String? accountId,
    required BigInt thresholdMinor,
    required CurrencyCode currency,
    required bool isActive,
    int? daysBefore,
  }) async {
    final rule = AlertRule(
      id: 'rule-${type.value}-${accountId ?? currency.code}',
      type: type,
      accountId: accountId,
      thresholdMinor: thresholdMinor,
      currency: currency,
      daysBefore: daysBefore,
      isActive: isActive,
      hysteresisMinor:
          LowBalanceEvaluator.defaultHysteresisMinor(thresholdMinor, currency),
      isTriggered: false,
      updatedAt: DateTime.now(),
    );
    savedRules.removeWhere((r) => r.id == rule.id);
    savedRules.add(rule);
    return rule;
  }

  @override
  Future<bool> deleteRule(String ruleId) async {
    savedRules.removeWhere((r) => r.id == ruleId);
    return true;
  }
}

class _FixedLocaleNotifier extends LocaleNotifier {
  _FixedLocaleNotifier(this._locale);
  final Locale _locale;

  @override
  Locale build() => _locale;
}

void main() {
  group('Module 7 Phase 4 — Low Balance Hysteresis & Deep Link Rules', () {
    test('fires once on crossing below threshold and re-arms only above threshold + hysteresis', () {
      final threshold = BigInt.from(1000); // $10.00
      final hysteresis =
          LowBalanceEvaluator.defaultHysteresisMinor(threshold, CurrencyCode.usd);
      expect(hysteresis, BigInt.from(100)); // $1.00 buffer

      // 1. Crosses below $10 ($8.00) while armed -> fires ONCE
      final t1 = LowBalanceEvaluator.evaluateCrossing(
        balanceMinor: BigInt.from(800),
        thresholdMinor: threshold,
        hysteresisMinor: hysteresis,
        currentlyTriggered: false,
      );
      expect(t1.shouldFire, isTrue);
      expect(t1.nextTriggered, isTrue);

      // 2. Drops further ($5.00) while already triggered -> does NOT spam
      final t2 = LowBalanceEvaluator.evaluateCrossing(
        balanceMinor: BigInt.from(500),
        thresholdMinor: threshold,
        hysteresisMinor: hysteresis,
        currentlyTriggered: t1.nextTriggered,
      );
      expect(t2.shouldFire, isFalse);
      expect(t2.nextTriggered, isTrue);

      // 3. Recovers to $10.50 (above $10 but below $11 re-arm) -> stays triggered
      final t3 = LowBalanceEvaluator.evaluateCrossing(
        balanceMinor: BigInt.from(1050),
        thresholdMinor: threshold,
        hysteresisMinor: hysteresis,
        currentlyTriggered: t2.nextTriggered,
      );
      expect(t3.shouldFire, isFalse);
      expect(t3.rearmed, isFalse);
      expect(t3.nextTriggered, isTrue);

      // 4. Recovers to $11.00 (>= $10 + $1) -> re-arms!
      final t4 = LowBalanceEvaluator.evaluateCrossing(
        balanceMinor: BigInt.from(1100),
        thresholdMinor: threshold,
        hysteresisMinor: hysteresis,
        currentlyTriggered: t3.nextTriggered,
      );
      expect(t4.shouldFire, isFalse);
      expect(t4.rearmed, isTrue);
      expect(t4.nextTriggered, isFalse);

      // 5. Drops again ($9.50) after re-arm -> fires again!
      final t5 = LowBalanceEvaluator.evaluateCrossing(
        balanceMinor: BigInt.from(950),
        thresholdMinor: threshold,
        hysteresisMinor: hysteresis,
        currentlyTriggered: t4.nextTriggered,
      );
      expect(t5.shouldFire, isTrue);
      expect(t5.nextTriggered, isTrue);
    });

    test('computes currency-aware KHR hysteresis and routes low_balance to Transfer', () {
      final khrThreshold =
          LowBalanceEvaluator.defaultLowBalanceThreshold(CurrencyCode.khr);
      expect(khrThreshold, BigInt.from(4000000)); // 40,000 KHR
      final khrHyst = LowBalanceEvaluator.defaultHysteresisMinor(
        khrThreshold,
        CurrencyCode.khr,
      );
      expect(khrHyst, BigInt.from(400000)); // 4,000 KHR

      final notif = NotificationItem(
        id: 'low-1',
        type: 'low_balance',
        category: NotificationCategory.reminder,
        relatedEntityType: 'account',
        relatedEntityId: 'acc-1',
        params: const {'action': 'top_up', 'account_last4': '1234'},
        timestamp: DateTime.now(),
      );
      expect(NotificationDeepLink.resolveRoute(notif), AppRoutes.transfer);
    });
  });

  group('Module 7 Phase 4 — AlertRulesScreen UI', () {
    testWidgets(
      'allows configuring per-account threshold presets, shows preview + re-arm buffer, and saves rule',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fakeRepo = _FakeAlertRuleRepository();
        final accounts = [
          BankAccount(
            id: 'acc-usd',
            userId: 'u-1',
            accountNo: '001122334455',
            nickname: 'Main USD',
            type: AccountType.current,
            currency: CurrencyCode.usd,
            balance: Money.fromMinorUnits(BigInt.from(50000), CurrencyCode.usd),
            status: AccountStatus.active,
            createdAt: DateTime(2026, 1, 1),
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_FakeAuthController.new),
              accountsProvider.overrideWith(() => _FakeAccountsNotifier(accounts)),
              alertRuleRepositoryProvider.overrideWithValue(fakeRepo),
              localeProvider.overrideWith(
                () => _FixedLocaleNotifier(const Locale('en')),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const AlertRulesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Main USD'), findsOneWidget);
        expect(find.textContaining('4455'), findsWidgets);

        // Toggle ON and choose $50.00 preset
        await tester.tap(find.byKey(const ValueKey('low-bal-switch-acc-usd')));
        await tester.pumpAndSettle();

        await tester.tap(find.text(r'$50.00'));
        await tester.pumpAndSettle();

        // Preview and hysteresis re-arm ($50 + $5 = $55.00) update live
        expect(find.textContaining(r'below $50.00'), findsOneWidget);
        expect(find.textContaining(r'$55.00'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('low-bal-save-acc-usd')));
        await tester.pumpAndSettle();

        expect(fakeRepo.savedRules.length, 1);
        expect(fakeRepo.savedRules.first.isActive, isTrue);
        expect(fakeRepo.savedRules.first.thresholdMinor, BigInt.from(5000));
      },
    );

    testWidgets('shows Offline state when rules fetch fails with network error', (
      tester,
    ) async {
      final offlineRepo = _FakeAlertRuleRepository(
        errorToThrow: const NotificationFailure(NotificationFailureCode.network),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_FakeAuthController.new),
            accountsProvider.overrideWith(() => _FakeAccountsNotifier(const [])),
            alertRuleRepositoryProvider.overrideWithValue(offlineRepo),
            localeProvider.overrideWith(
              () => _FixedLocaleNotifier(const Locale('en')),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const AlertRulesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('You are offline'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}

