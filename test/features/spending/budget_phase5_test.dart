import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/spending/domain/budget_calculator.dart';
import 'package:demo_bank_app/features/spending/domain/budget_models.dart';
import 'package:demo_bank_app/features/spending/domain/budget_repository.dart';
import 'package:demo_bank_app/features/spending/domain/spending_category.dart';
import 'package:demo_bank_app/features/spending/domain/spending_repository.dart';
import 'package:demo_bank_app/features/spending/presentation/budget_history_screen.dart';
import 'package:demo_bank_app/features/spending/presentation/budget_providers.dart';
import 'package:demo_bank_app/features/spending/presentation/budgets_screen.dart';
import 'package:demo_bank_app/features/spending/presentation/spending_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestAuthController extends AuthController {
  @override
  Future<AuthStateSnapshot> build() async => AuthStateSnapshot(
        status: AuthFlowStatus.authenticated,
        profile: UserProfile(
          id: 'u1',
          fullName: 'Sok Panha',
          hasPin: true,
          createdAt: DateTime(2026),
        ),
      );
}

class _FakeSpendingRepo extends EmptySpendingRepository {
  const _FakeSpendingRepo(this.categories);
  final List<SpendingCategory> categories;
  @override
  Future<List<SpendingCategory>> fetchCategories({
    bool includeHidden = false,
  }) async => categories;
}

class _FakeBudgetRepo implements BudgetRepository {
  _FakeBudgetRepo({
    this.items = const [],
    this.history = const [],
  });

  List<BudgetStatusItem> items;
  List<BudgetHistoryEntry> history;
  int upsertCalls = 0;
  int copyCalls = 0;

  @override
  Future<List<BudgetStatusItem>> fetchBudgetOverview({
    required DateTime month,
    required CurrencyCode currency,
  }) async => items;

  @override
  Future<List<BudgetHistoryEntry>> fetchBudgetHistory({
    required CurrencyCode currency,
    int months = 6,
  }) async => history;

  @override
  Future<void> upsertBudget({
    required DateTime month,
    required CurrencyCode currency,
    required Money limit,
    String? categoryId,
    int alertPercent = 80,
    bool rollover = false,
  }) async {
    upsertCalls++;
  }

  @override
  Future<void> deleteBudget(String budgetId) async {
    items = items.where((b) => b.id != budgetId).toList();
  }

  @override
  Future<int> copyLastMonthBudgets({
    required DateTime targetMonth,
    required CurrencyCode currency,
  }) async {
    copyCalls++;
    return 2;
  }

  @override
  Stream<void> watchBudgetChanges() => const Stream.empty();
}

void main() {
  group('BudgetCalculator (integer math & daily allowance)', () {
    test('classifies green, amber (at alert_percent), and red (at 100%)', () {
      expect(
        BudgetCalculator.healthLevel(
          spentMinor: BigInt.from(7999),
          effectiveLimitMinor: BigInt.from(10000),
          alertPercent: 80,
        ),
        BudgetHealthLevel.healthy,
      );
      expect(
        BudgetCalculator.healthLevel(
          spentMinor: BigInt.from(8000),
          effectiveLimitMinor: BigInt.from(10000),
          alertPercent: 80,
        ),
        BudgetHealthLevel.warning,
      );
      expect(
        BudgetCalculator.healthLevel(
          spentMinor: BigInt.from(10000),
          effectiveLimitMinor: BigInt.from(10000),
          alertPercent: 80,
        ),
        BudgetHealthLevel.exceeded,
      );
    });

    test('computes daily allowance with integer floor division', () {
      // Nov has 30 days; on Nov 21 there are 10 days remaining (21..30 inclusive)
      final now = DateTime(2026, 11, 21);
      final month = DateTime(2026, 11, 1);
      expect(
        BudgetCalculator.remainingDaysInMonth(month: month, now: now),
        10,
      );

      final daily = BudgetCalculator.computeDailyAllowance(
        remaining: Money.parse('315.00', CurrencyCode.usd),
        month: month,
        now: now,
      );
      expect(daily, Money.parse('31.50', CurrencyCode.usd));

      // Floor division: $10.00 over 3 days (Nov 28..30) => $3.33/day (not $3.34)
      final dailyFloor = BudgetCalculator.computeDailyAllowance(
        remaining: Money.parse('10.00', CurrencyCode.usd),
        month: month,
        now: DateTime(2026, 11, 28),
      );
      expect(dailyFloor, Money.parse('3.33', CurrencyCode.usd));

      // Past month returns null
      expect(
        BudgetCalculator.computeDailyAllowance(
          remaining: Money.parse('50.00', CurrencyCode.usd),
          month: DateTime(2026, 10, 1),
          now: now,
        ),
        isNull,
      );
    });
  });

  group('Budget Phase 5 UI flows (with AppTheme.dark)', () {
    testWidgets(
        'BudgetsScreen displays daily allowance, rollover, alert pills, over-budget culprit transactions, and copies last month',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final now = DateTime.now();
      final thisMonth = DateTime(now.year, now.month, 1);

      final overall = BudgetStatusItem(
        id: 'b-overall',
        month: thisMonth,
        currency: CurrencyCode.usd,
        limit: Money.parse('500.00', CurrencyCode.usd),
        rollover: true,
        rolloverBonus: Money.parse('50.00', CurrencyCode.usd),
        effectiveLimit: Money.parse('550.00', CurrencyCode.usd),
        spent: Money.parse('250.00', CurrencyCode.usd),
        remaining: Money.parse('300.00', CurrencyCode.usd),
        alertPercent: 80,
        warningSent: false,
        exceededSent: false,
      );

      final foodOver = BudgetStatusItem(
        id: 'b-food',
        categoryId: 'cat-food',
        categoryNameKm: 'អាហារ',
        categoryNameEn: 'Food',
        categoryIcon: 'restaurant',
        categoryColorHex: '#F59E0B',
        month: thisMonth,
        currency: CurrencyCode.usd,
        limit: Money.parse('100.00', CurrencyCode.usd),
        rollover: false,
        rolloverBonus: Money.fromMinorUnits(BigInt.zero, CurrencyCode.usd),
        effectiveLimit: Money.parse('100.00', CurrencyCode.usd),
        spent: Money.parse('135.00', CurrencyCode.usd),
        remaining: Money.parse('-35.00', CurrencyCode.usd),
        alertPercent: 80,
        warningSent: true,
        exceededSent: true,
        overBudgetTransactions: [
          OverBudgetTransaction(
            id: 'tx-big',
            amount: Money.parse('65.00', CurrencyCode.usd),
            counterpartyName: 'Steakhouse Dinner',
            createdAt: DateTime(now.year, now.month, 10),
          ),
        ],
      );

      final repo = _FakeBudgetRepo(items: [overall, foodOver]);
      const foodCat = SpendingCategory(
        id: 'cat-food',
        nameKm: 'អាហារ',
        nameEn: 'Food',
        icon: 'restaurant',
        colorHex: '#F59E0B',
        kind: CategoryKind.expense,
        isDefault: true,
        isHidden: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            budgetRepositoryProvider.overrideWithValue(repo),
            spendingRepositoryProvider
                .overrideWithValue(const _FakeSpendingRepo([foodCat])),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const BudgetsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Overall Monthly Budget'), findsOneWidget);
      expect(find.textContaining('+50.00 USD rollover'), findsOneWidget);
      expect(find.textContaining('You can spend'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Transactions causing overspend'), findsOneWidget);
      expect(find.textContaining('Steakhouse Dinner'), findsOneWidget);
      expect(find.text('100% alert sent'), findsOneWidget);

      // Scroll back and tap Copy Last Month
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy Last Month'));
      await tester.pumpAndSettle();

      expect(repo.copyCalls, 1);
    });

    testWidgets('BudgetHistoryScreen displays On Budget and Exceeded months',
        (tester) async {
      final repo = _FakeBudgetRepo(
        history: [
          BudgetHistoryEntry(
            month: DateTime(2026, 11, 1),
            currency: CurrencyCode.usd,
            totalLimit: Money.parse('500.00', CurrencyCode.usd),
            totalSpent: Money.parse('420.00', CurrencyCode.usd),
            budgetCount: 3,
            exceededCount: 0,
          ),
          BudgetHistoryEntry(
            month: DateTime(2026, 10, 1),
            currency: CurrencyCode.usd,
            totalLimit: Money.parse('500.00', CurrencyCode.usd),
            totalSpent: Money.parse('560.00', CurrencyCode.usd),
            budgetCount: 3,
            exceededCount: 1,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            budgetRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const BudgetHistoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('On Budget'), findsOneWidget);
      expect(find.text('Exceeded (1)'), findsOneWidget);
    });
  });
}

