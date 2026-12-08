import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/spending/data/supabase_spending_repository.dart';
import 'package:demo_bank_app/features/spending/domain/spending_category.dart';
import 'package:demo_bank_app/features/spending/domain/spending_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final spendingRepositoryProvider = Provider<SpendingRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseSpendingRepository(Supabase.instance.client);
  }
  return const EmptySpendingRepository();
});

final spendingCategoriesProvider =
    FutureProvider.family<List<SpendingCategory>, bool>((ref, includeHidden) {
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );
  if (authStatus != AuthFlowStatus.authenticated) return const [];
  return ref
      .watch(spendingRepositoryProvider)
      .fetchCategories(includeHidden: includeHidden);
});

typedef SpendingSummaryQuery = ({
  DateTime anchorDate,
  CurrencyCode currency,
  TrackingPeriod period,
});

final spendingSummaryProvider =
    FutureProvider.family<MonthlyCashflowSummary, SpendingSummaryQuery>(
        (ref, query) {
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );
  if (authStatus != AuthFlowStatus.authenticated) {
    return MonthlyCashflowSummary.empty(query.currency, query.period);
  }
  return ref.watch(spendingRepositoryProvider).fetchMonthlySummary(
        anchorDate: query.anchorDate,
        currency: query.currency,
        period: query.period,
      );
});

typedef CategoryBreakdownQuery = ({
  DateTime anchorDate,
  CurrencyCode currency,
  CategoryKind kind,
  TrackingPeriod period,
});

final categoryBreakdownProvider = FutureProvider.family<
    List<CategoryBreakdownItem>, CategoryBreakdownQuery>((ref, query) {
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );
  if (authStatus != AuthFlowStatus.authenticated) return const [];
  return ref.watch(spendingRepositoryProvider).fetchCategoryBreakdown(
        anchorDate: query.anchorDate,
        currency: query.currency,
        kind: query.kind,
        period: query.period,
      );
});

typedef CategorizedTxQuery = ({
  DateTime? anchorDate,
  TrackingPeriod period,
  CurrencyCode currency,
  String? categoryId,
  String search,
});

final categorizedTransactionsProvider = FutureProvider.family<
    List<CategorizedTransaction>, CategorizedTxQuery>((ref, query) {
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );
  if (authStatus != AuthFlowStatus.authenticated) return const [];
  return ref.watch(spendingRepositoryProvider).fetchCategorizedTransactions(
        anchorDate: query.anchorDate,
        period: query.period,
        currency: query.currency,
        categoryId: query.categoryId,
        search: query.search,
      );
});

