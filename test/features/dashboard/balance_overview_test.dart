import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/domain/monthly_summary.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/monthly_summary_card.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/total_balance_card.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockSecureStorage implements SecureStorageService {
  final Map<String, String> _storage = {};

  @override
  Future<void> write(String key, String value) async {
    _storage[key] = value;
  }

  @override
  Future<String?> read(String key) async => _storage[key];

  @override
  Future<void> delete(String key) async {
    _storage.remove(key);
  }

  @override
  Future<bool> isBiometricEnabled() async => false;

  @override
  Future<void> setBiometricEnabled(bool enabled) async {}
}

void main() {
  group('Phase 3 - MultiCurrencyTotals & Calculations', () {
    test('separates USD and KHR totals without conversion', () async {
      final container = ProviderContainer(
        overrides: [
          accountsProvider.overrideWith(
            () => _FakeAccountsNotifier([
              BankAccount(
                id: 'acc-usd-1',
                userId: 'u1',
                accountNo: '111222333',
                currency: CurrencyCode.usd,
                balance: Money.parse('1000.00', CurrencyCode.usd),
                availableBalance: Money.parse('950.00', CurrencyCode.usd),
                status: AccountStatus.active,
                createdAt: DateTime(2026),
              ),
              BankAccount(
                id: 'acc-usd-2',
                userId: 'u1',
                accountNo: '222333444',
                currency: CurrencyCode.usd,
                balance: Money.parse('250.00', CurrencyCode.usd),
                availableBalance: Money.parse('250.00', CurrencyCode.usd),
                status: AccountStatus.active,
                createdAt: DateTime(2026),
              ),
              BankAccount(
                id: 'acc-khr-1',
                userId: 'u1',
                accountNo: '444555666',
                currency: CurrencyCode.khr,
                balance: Money.parse('4000000.00', CurrencyCode.khr),
                availableBalance: Money.parse('3800000.00', CurrencyCode.khr),
                status: AccountStatus.active,
                createdAt: DateTime(2026),
              ),
              // Closed account should NOT be counted in totals
              BankAccount(
                id: 'acc-closed',
                userId: 'u1',
                accountNo: '999888777',
                currency: CurrencyCode.usd,
                balance: Money.parse('500.00', CurrencyCode.usd),
                status: AccountStatus.closed,
                createdAt: DateTime(2026),
              ),
            ]),
          ),
        ],
      );

      await container.read(accountsProvider.future);
      final totals = container.read(multiCurrencyTotalsProvider);

      expect(totals.totalUsd, equals(Money.parse('1250.00', CurrencyCode.usd)));
      expect(totals.totalAvailableUsd, equals(Money.parse('1200.00', CurrencyCode.usd)));
      expect(totals.totalKhr, equals(Money.parse('4000000.00', CurrencyCode.khr)));
      expect(totals.totalAvailableKhr, equals(Money.parse('3800000.00', CurrencyCode.khr)));
    });

    test('BalanceHiddenNotifier toggles state and persists to storage', () async {
      final mockStorage = _MockSecureStorage();
      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(mockStorage),
        ],
      );

      final notifier = container.read(balanceHiddenProvider.notifier);
      expect(container.read(balanceHiddenProvider), isFalse);

      notifier.toggle();
      expect(container.read(balanceHiddenProvider), isTrue);
      expect(await mockStorage.read('preference_hide_balance'), equals('true'));

      notifier.toggle();
      expect(container.read(balanceHiddenProvider), isFalse);
      expect(await mockStorage.read('preference_hide_balance'), equals('false'));
    });

    test('MonthlySummary net calculation and weekly bars', () {
      final summary = MonthlySummary(
        year: 2026,
        month: 11,
        incomeUsd: Money.parse('1500.00', CurrencyCode.usd),
        expenseUsd: Money.parse('600.00', CurrencyCode.usd),
        incomeKhr: Money.parse('5000000.00', CurrencyCode.khr),
        expenseKhr: Money.parse('2000000.00', CurrencyCode.khr),
        weeklyBarsUsd: [
          WeeklyBarData(
            weekNumber: 1,
            label: 'W1',
            incomeMinor: BigInt.from(100000), // $1000.00
            expenseMinor: BigInt.from(20000), // $200.00
          ),
        ],
        weeklyBarsKhr: const [],
      );

      expect(summary.getNetUsd(), equals(Money.parse('900.00', CurrencyCode.usd)));
      expect(summary.getNetKhr(), equals(Money.parse('3000000.00', CurrencyCode.khr)));
      expect(summary.weeklyBarsUsd.first.incomeMajor, equals(1000.0));
      expect(summary.weeklyBarsUsd.first.expenseMajor, equals(200.0));
    });
  });

  group('Phase 3 - Presentation Widgets', () {
    testWidgets('TotalBalanceCard renders USD and KHR and reacts to hide toggle', (tester) async {
      final totals = MultiCurrencyTotals(
        totalUsd: Money.parse('1250.00', CurrencyCode.usd),
        totalKhr: Money.parse('5000000.00', CurrencyCode.khr),
        totalAvailableUsd: Money.parse('1200.00', CurrencyCode.usd),
        totalAvailableKhr: Money.parse('4800000.00', CurrencyCode.khr),
      );

      var isHidden = false;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return TotalBalanceCard(
                  totals: totals,
                  isBalanceHidden: isHidden,
                  localeCode: 'en',
                  onToggleHidden: () => setState(() => isHidden = !isHidden),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Total Balance'), findsOneWidget);
      expect(find.text('1,250.00 USD'), findsOneWidget);
      expect(find.text('៛ 5,000,000'), findsOneWidget);

      // Tap eye toggle button to hide balance
      final eyeButton = find.byType(IconButton);
      await tester.tap(eyeButton);
      await tester.pumpAndSettle();

      // Check balances are now masked
      expect(find.text('••••••'), findsWidgets);
      expect(find.text('1,250.00 USD'), findsNothing);
    });

    testWidgets('MonthlySummaryCard renders Income, Expense, Net KPI and BarChart', (tester) async {
      final now = DateTime.now();
      final summary = MonthlySummary(
        year: now.year,
        month: now.month,
        incomeUsd: Money.parse('1200.00', CurrencyCode.usd),
        expenseUsd: Money.parse('450.00', CurrencyCode.usd),
        incomeKhr: Money.parse('4000000.00', CurrencyCode.khr),
        expenseKhr: Money.parse('1200000.00', CurrencyCode.khr),
        weeklyBarsUsd: List.generate(4, (i) {
          return WeeklyBarData(
            weekNumber: i + 1,
            label: 'W${i + 1}',
            incomeMinor: BigInt.from(30000), // $300.00
            expenseMinor: BigInt.from(11250), // $112.50
          );
        }),
        weeklyBarsKhr: List.generate(4, (i) {
          return WeeklyBarData(
            weekNumber: i + 1,
            label: 'W${i + 1}',
            incomeMinor: BigInt.from(100000000),
            expenseMinor: BigInt.from(30000000),
          );
        }),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            monthlySummaryProvider.overrideWith((ref) async => summary),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                child: MonthlySummaryCard(localeCode: 'en'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Monthly Summary'), findsOneWidget);
      expect(find.text('+1,200.00 USD'), findsOneWidget);
      expect(find.text('-450.00 USD'), findsOneWidget);
      expect(find.text('+750.00 USD'), findsOneWidget);
      expect(find.byType(BarChart), findsOneWidget);

      // Switch to KHR
      await tester.tap(find.text('KHR'));
      await tester.pumpAndSettle();

      expect(find.text('+៛ 4,000,000'), findsOneWidget);
      expect(find.text('-៛ 1,200,000'), findsOneWidget);
      expect(find.text('+៛ 2,800,000'), findsOneWidget);
    });
  });
}

class _FakeAccountsNotifier extends AccountsNotifier {
  _FakeAccountsNotifier(this._accounts);
  final List<BankAccount> _accounts;

  @override
  Future<List<BankAccount>> build() async => _accounts;
}
