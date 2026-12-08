import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/spending/domain/spending_category.dart';
import 'package:demo_bank_app/features/spending/domain/spending_repository.dart';
import 'package:demo_bank_app/features/spending/presentation/manage_categories_screen.dart';
import 'package:demo_bank_app/features/spending/presentation/spending_dashboard_screen.dart';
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

class _FakeSpendingRepo implements SpendingRepository {
  _FakeSpendingRepo({
    required this.categories,
    required this.summary,
    required this.breakdown,
    required this.transactions,
  });

  List<SpendingCategory> categories;
  MonthlyCashflowSummary summary;
  List<CategoryBreakdownItem> breakdown;
  List<CategorizedTransaction> transactions;

  int setCategoryCalls = 0;
  bool? lastApplyToSimilar;
  String? lastSelectedCategoryId;
  int upsertCustomCalls = 0;
  int toggleHiddenCalls = 0;
  TrackingPeriod? lastRequestedPeriod;

  @override
  Future<List<SpendingCategory>> fetchCategories({
    bool includeHidden = false,
  }) async {
    if (includeHidden) return categories;
    return categories.where((c) => !c.isHidden).toList();
  }

  @override
  Future<SpendingCategory> upsertCustomCategory({
    String? categoryId,
    required String nameKm,
    required String nameEn,
    required String icon,
    required String colorHex,
    required CategoryKind kind,
  }) async {
    upsertCustomCalls++;
    final created = SpendingCategory(
      id: categoryId ?? 'cat-custom-$upsertCustomCalls',
      nameKm: nameKm,
      nameEn: nameEn,
      icon: icon,
      colorHex: colorHex,
      kind: kind,
      isDefault: false,
      isHidden: false,
      userId: 'u1',
    );
    categories = [...categories, created];
    return created;
  }

  @override
  Future<void> setCategoryHidden({
    required String categoryId,
    required bool isHidden,
  }) async {
    toggleHiddenCalls++;
    categories = [
      for (final c in categories)
        if (c.id == categoryId)
          SpendingCategory(
            id: c.id,
            code: c.code,
            userId: c.userId,
            nameKm: c.nameKm,
            nameEn: c.nameEn,
            icon: c.icon,
            colorHex: c.colorHex,
            kind: c.kind,
            isDefault: c.isDefault,
            isHidden: isHidden,
          )
        else
          c,
    ];
  }

  @override
  Future<MonthlyCashflowSummary> fetchMonthlySummary({
    required DateTime anchorDate,
    required CurrencyCode currency,
    required TrackingPeriod period,
  }) async {
    lastRequestedPeriod = period;
    return summary;
  }

  @override
  Future<List<CategoryBreakdownItem>> fetchCategoryBreakdown({
    required DateTime anchorDate,
    required CurrencyCode currency,
    required CategoryKind kind,
    required TrackingPeriod period,
  }) async => breakdown;

  @override
  Future<List<CategorizedTransaction>> fetchCategorizedTransactions({
    DateTime? anchorDate,
    TrackingPeriod period = TrackingPeriod.monthly,
    CurrencyCode? currency,
    String? categoryId,
    String? search,
    bool includeInternal = true,
    int limit = 100,
  }) async {
    return transactions.where((tx) {
      if (categoryId != null && tx.categoryId != categoryId) return false;
      if (search != null && search.isNotEmpty) {
        final q = search.toLowerCase();
        final text =
            '${tx.counterpartyName ?? ''} ${tx.note ?? ''} ${tx.categoryNameEn ?? ''}'
                .toLowerCase();
        if (!text.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<SetCategoryResult> setTransactionCategory({
    required String transactionId,
    required String categoryId,
    required bool applyToSimilar,
  }) async {
    setCategoryCalls++;
    lastApplyToSimilar = applyToSimilar;
    lastSelectedCategoryId = categoryId;
    return SetCategoryResult(
      transactionId: transactionId,
      categoryId: categoryId,
      ruleCreated: applyToSimilar,
      similarUpdated: applyToSimilar ? 3 : 0,
    );
  }
}

void main() {
  final foodCat = const SpendingCategory(
    id: 'cat-food',
    code: 'food',
    nameKm: 'អាហារ & ភេសជ្ជៈ',
    nameEn: 'Food',
    icon: 'restaurant',
    colorHex: '#F59E0B',
    kind: CategoryKind.expense,
    isDefault: true,
    isHidden: false,
  );

  final billsCat = const SpendingCategory(
    id: 'cat-bills',
    code: 'bills',
    nameKm: 'វិក្កយបត្រ & ទូរស័ព្ទ',
    nameEn: 'Bills',
    icon: 'receipt_long',
    colorHex: '#8B5CF6',
    kind: CategoryKind.expense,
    isDefault: true,
    isHidden: false,
  );

  final salaryCat = const SpendingCategory(
    id: 'cat-salary',
    code: 'salary',
    nameKm: 'ប្រាក់ខែ & ចំណូល',
    nameEn: 'Salary',
    icon: 'payments',
    colorHex: '#10B981',
    kind: CategoryKind.income,
    isDefault: true,
    isHidden: false,
  );

  group('Spending Phase 4 models', () {
    test('formats integer basis points share cleanly and marks savings/internal excluded', () {
      final item = CategoryBreakdownItem(
        categoryId: 'cat-food',
        nameKm: 'អាហារ',
        nameEn: 'Food',
        icon: 'restaurant',
        colorHex: '#F59E0B',
        kind: CategoryKind.expense,
        total: Money.parse('120.00', CurrencyCode.usd),
        txCount: 4,
        shareBp: 3750,
      );
      expect(item.sharePercentDisplay, '37.5%');
      expect(item.shareRatio, closeTo(0.375, 0.0001));
      expect(TransactionFlowKind.savings.isExcludedFromCashflow, isTrue);
      expect(TransactionFlowKind.internal.isExcludedFromCashflow, isTrue);
      expect(TransactionFlowKind.expense.isExcludedFromCashflow, isFalse);
    });
  });

  group('Spending Phase 4 UI flows (with AppTheme.dark)', () {
    testWidgets(
        'SpendingDashboardScreen shows income/expense/net, excluded savings, period toggle, and category override with apply-to-similar',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final repo = _FakeSpendingRepo(
        categories: [foodCat, billsCat, salaryCat],
        summary: MonthlyCashflowSummary(
          currency: CurrencyCode.usd,
          period: TrackingPeriod.monthly,
          income: Money.parse('1200.00', CurrencyCode.usd),
          expense: Money.parse('320.00', CurrencyCode.usd),
          net: Money.parse('880.00', CurrencyCode.usd),
          savingsMoved: Money.parse('150.00', CurrencyCode.usd),
          internalMoved: Money.parse('50.00', CurrencyCode.usd),
          transactionCount: 6,
          buckets: [
            CashflowBucket(
              label: '2026-11-18',
              income: Money.parse('1200.00', CurrencyCode.usd),
              expense: Money.parse('320.00', CurrencyCode.usd),
            ),
          ],
        ),
        breakdown: [
          CategoryBreakdownItem(
            categoryId: 'cat-food',
            nameKm: 'អាហារ & ភេសជ្ជៈ',
            nameEn: 'Food',
            icon: 'restaurant',
            colorHex: '#F59E0B',
            kind: CategoryKind.expense,
            total: Money.parse('200.00', CurrencyCode.usd),
            txCount: 3,
            shareBp: 6250,
          ),
        ],
        transactions: [
          CategorizedTransaction(
            id: 'tx-1',
            amount: Money.parse('12.50', CurrencyCode.usd),
            type: 'qr_payment',
            flowKind: TransactionFlowKind.expense,
            createdAt: DateTime(2026, 11, 18, 9, 30),
            categorySource: 'auto',
            counterpartyName: 'Brown Coffee',
            categoryId: 'cat-food',
            categoryNameKm: 'អាហារ & ភេសជ្ជៈ',
            categoryNameEn: 'Food',
            categoryIcon: 'restaurant',
            categoryColorHex: '#F59E0B',
          ),
          CategorizedTransaction(
            id: 'tx-sav',
            amount: Money.parse('150.00', CurrencyCode.usd),
            type: 'transfer_out',
            flowKind: TransactionFlowKind.savings,
            createdAt: DateTime(2026, 11, 18, 8, 0),
            categorySource: 'auto',
            counterpartyName: 'Goal: Japan',
            reference: 'GOAL-1234',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            spendingRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SpendingDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('+1,200.00 USD'), findsOneWidget);
      expect(find.text('-320.00 USD'), findsOneWidget);
      expect(find.text('+880.00 USD'), findsOneWidget);
      expect(find.textContaining('Excluded from totals: Savings 150.00 USD'), findsOneWidget);

      // Toggle to Weekly period
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      expect(repo.lastRequestedPeriod, TrackingPeriod.weekly);

      // Scroll down to categorized transactions and tap Brown Coffee to override category
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('Brown Coffee'), findsOneWidget);
      await tester.tap(find.text('Brown Coffee'));
      await tester.pumpAndSettle();

      expect(find.text('Change Transaction Category'), findsOneWidget);
      expect(find.text('Apply to similar transactions?'), findsOneWidget);

      // Pick Bills inside modal sheet and save
      await tester.tap(find.text('Bills').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Category'));
      await tester.pumpAndSettle();

      expect(repo.setCategoryCalls, 1);
      expect(repo.lastSelectedCategoryId, 'cat-bills');
      expect(repo.lastApplyToSimilar, isTrue);
    });

    testWidgets('ManageCategoriesScreen toggles hide and creates a custom category',
        (tester) async {
      final repo = _FakeSpendingRepo(
        categories: [foodCat, salaryCat],
        summary: MonthlyCashflowSummary.empty(
          CurrencyCode.usd,
          TrackingPeriod.monthly,
        ),
        breakdown: const [],
        transactions: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            spendingRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ManageCategoriesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Salary'), findsOneWidget);

      // Hide Food category
      await tester.tap(find.byIcon(Icons.visibility_outlined).first);
      await tester.pumpAndSettle();
      expect(repo.toggleHiddenCalls, 1);

      // Add custom category
      await tester.tap(find.text('Add Custom Category'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'កាហ្វេ');
      await tester.enterText(find.byType(TextField).at(1), 'Coffee');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(repo.upsertCustomCalls, 1);
      expect(find.text('Coffee'), findsOneWidget);
    });
  });
}

