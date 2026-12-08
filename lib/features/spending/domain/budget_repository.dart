import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/spending/domain/budget_models.dart';

/// Repository contract for Module 4 Phase 5 (Monthly Budgeting & Alerts).
abstract class BudgetRepository {
  Future<List<BudgetStatusItem>> fetchBudgetOverview({
    required DateTime month,
    required CurrencyCode currency,
  });

  Future<List<BudgetHistoryEntry>> fetchBudgetHistory({
    required CurrencyCode currency,
    int months = 6,
  });

  Future<void> upsertBudget({
    required DateTime month,
    required CurrencyCode currency,
    required Money limit,
    String? categoryId,
    int alertPercent = 80,
    bool rollover = false,
  });

  Future<void> deleteBudget(String budgetId);

  Future<int> copyLastMonthBudgets({
    required DateTime targetMonth,
    required CurrencyCode currency,
  });

  Stream<void> watchBudgetChanges();
}

class EmptyBudgetRepository implements BudgetRepository {
  const EmptyBudgetRepository();

  @override
  Future<List<BudgetStatusItem>> fetchBudgetOverview({
    required DateTime month,
    required CurrencyCode currency,
  }) async => const [];

  @override
  Future<List<BudgetHistoryEntry>> fetchBudgetHistory({
    required CurrencyCode currency,
    int months = 6,
  }) async => const [];

  @override
  Future<void> upsertBudget({
    required DateTime month,
    required CurrencyCode currency,
    required Money limit,
    String? categoryId,
    int alertPercent = 80,
    bool rollover = false,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Future<void> deleteBudget(String budgetId) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Future<int> copyLastMonthBudgets({
    required DateTime targetMonth,
    required CurrencyCode currency,
  }) async => 0;

  @override
  Stream<void> watchBudgetChanges() => const Stream.empty();
}

