import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/spending/data/supabase_budget_repository.dart';
import 'package:demo_bank_app/features/spending/domain/budget_models.dart';
import 'package:demo_bank_app/features/spending/domain/budget_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseBudgetRepository(Supabase.instance.client);
  }
  return const EmptyBudgetRepository();
});

typedef BudgetOverviewQuery = ({DateTime month, CurrencyCode currency});

final budgetOverviewProvider =
    FutureProvider.family<List<BudgetStatusItem>, BudgetOverviewQuery>(
        (ref, query) {
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );
  if (authStatus != AuthFlowStatus.authenticated) return const [];
  return ref
      .watch(budgetRepositoryProvider)
      .fetchBudgetOverview(month: query.month, currency: query.currency);
});

final budgetHistoryProvider =
    FutureProvider.family<List<BudgetHistoryEntry>, CurrencyCode>(
        (ref, currency) {
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );
  if (authStatus != AuthFlowStatus.authenticated) return const [];
  return ref
      .watch(budgetRepositoryProvider)
      .fetchBudgetHistory(currency: currency, months: 6);
});

