import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/spending/domain/spending_category.dart';

/// Repository contract for Module 4 Phase 4 (Categories & Income/Expense Tracking).
/// Computes all analytics directly from the existing `transactions` table without
/// duplicating transaction data.
abstract class SpendingRepository {
  Future<List<SpendingCategory>> fetchCategories({bool includeHidden = false});

  Future<SpendingCategory> upsertCustomCategory({
    String? categoryId,
    required String nameKm,
    required String nameEn,
    required String icon,
    required String colorHex,
    required CategoryKind kind,
  });

  Future<void> setCategoryHidden({
    required String categoryId,
    required bool isHidden,
  });

  Future<MonthlyCashflowSummary> fetchMonthlySummary({
    required DateTime anchorDate,
    required CurrencyCode currency,
    required TrackingPeriod period,
  });

  Future<List<CategoryBreakdownItem>> fetchCategoryBreakdown({
    required DateTime anchorDate,
    required CurrencyCode currency,
    required CategoryKind kind,
    required TrackingPeriod period,
  });

  Future<List<CategorizedTransaction>> fetchCategorizedTransactions({
    DateTime? anchorDate,
    TrackingPeriod period = TrackingPeriod.monthly,
    CurrencyCode? currency,
    String? categoryId,
    String? search,
    bool includeInternal = true,
    int limit = 100,
  });

  Future<SetCategoryResult> setTransactionCategory({
    required String transactionId,
    required String categoryId,
    required bool applyToSimilar,
  });
}

class EmptySpendingRepository implements SpendingRepository {
  const EmptySpendingRepository();

  @override
  Future<List<SpendingCategory>> fetchCategories({
    bool includeHidden = false,
  }) async => const [];

  @override
  Future<SpendingCategory> upsertCustomCategory({
    String? categoryId,
    required String nameKm,
    required String nameEn,
    required String icon,
    required String colorHex,
    required CategoryKind kind,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Future<void> setCategoryHidden({
    required String categoryId,
    required bool isHidden,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Future<MonthlyCashflowSummary> fetchMonthlySummary({
    required DateTime anchorDate,
    required CurrencyCode currency,
    required TrackingPeriod period,
  }) async => MonthlyCashflowSummary.empty(currency, period);

  @override
  Future<List<CategoryBreakdownItem>> fetchCategoryBreakdown({
    required DateTime anchorDate,
    required CurrencyCode currency,
    required CategoryKind kind,
    required TrackingPeriod period,
  }) async => const [];

  @override
  Future<List<CategorizedTransaction>> fetchCategorizedTransactions({
    DateTime? anchorDate,
    TrackingPeriod period = TrackingPeriod.monthly,
    CurrencyCode? currency,
    String? categoryId,
    String? search,
    bool includeInternal = true,
    int limit = 100,
  }) async => const [];

  @override
  Future<SetCategoryResult> setTransactionCategory({
    required String transactionId,
    required String categoryId,
    required bool applyToSimilar,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }
}

