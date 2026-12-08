import 'dart:async';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/savings/data/supabase_savings_repository.dart';
import 'package:demo_bank_app/features/savings/domain/savings_account_summary.dart';
import 'package:demo_bank_app/features/savings/domain/savings_product.dart';
import 'package:demo_bank_app/features/savings/domain/savings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final savingsRepositoryProvider = Provider<SavingsRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseSavingsRepository(Supabase.instance.client);
  }
  return const EmptySavingsRepository();
});

final savingsProductsProvider = FutureProvider<List<SavingsProduct>>((ref) {
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );
  if (authStatus != AuthFlowStatus.authenticated) return const [];
  return ref.watch(savingsRepositoryProvider).fetchProducts();
});

class SavingsAccountsNotifier
    extends AsyncNotifier<List<SavingsAccountSummary>> {
  StreamSubscription<void>? _sub;

  @override
  Future<List<SavingsAccountSummary>> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    if (authStatus != AuthFlowStatus.authenticated) return const [];

    final repo = ref.watch(savingsRepositoryProvider);
    _sub?.cancel();
    _sub = repo.watchSavingsChanges().listen((_) {
      _silentRefresh();
    });
    ref.onDispose(() => _sub?.cancel());

    return repo.fetchSavingsAccounts();
  }

  Future<void> _silentRefresh() async {
    try {
      final list = await ref
          .read(savingsRepositoryProvider)
          .fetchSavingsAccounts();
      state = AsyncData(list);
    } catch (_) {
      // Preserve last known state on transient realtime failure
    }
  }

  Future<void> refresh({bool showLoading = false}) async {
    if (showLoading) {
      state = const AsyncLoading();
    }
    state = await AsyncValue.guard(
      () => ref.read(savingsRepositoryProvider).fetchSavingsAccounts(),
    );
  }
}

final savingsAccountsProvider =
    AsyncNotifierProvider<SavingsAccountsNotifier, List<SavingsAccountSummary>>(
  SavingsAccountsNotifier.new,
);

final savingsAccountDetailProvider =
    FutureProvider.family<SavingsAccountSummary?, String>((ref, accountId) {
  return ref.watch(savingsRepositoryProvider).fetchSavingsAccountDetail(accountId);
});

final savingsInterestHistoryProvider =
    FutureProvider.family<List<BankTransaction>, String>((ref, accountId) {
  return ref.watch(savingsRepositoryProvider).fetchInterestHistory(accountId);
});

