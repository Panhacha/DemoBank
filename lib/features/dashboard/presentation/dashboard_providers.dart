import 'dart:async';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/demo/demo_sandbox.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/data/supabase_account_repository.dart';
import 'package:demo_bank_app/features/dashboard/data/supabase_transaction_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/domain/monthly_summary.dart';
import 'package:demo_bank_app/features/dashboard/domain/transaction_repository.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  if (ref.watch(demoSandboxActiveProvider)) {
    return ref.watch(demoSandboxProvider);
  }
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseAccountRepository(Supabase.instance.client);
  }
  return const EmptyAccountRepository();
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  if (ref.watch(demoSandboxActiveProvider)) {
    return ref.watch(demoSandboxProvider);
  }
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseTransactionRepository(Supabase.instance.client);
  }
  return const EmptyTransactionRepository();
});

class AccountsNotifier extends AsyncNotifier<List<BankAccount>> {
  StreamSubscription<void>? _realtimeSub;

  @override
  Future<List<BankAccount>> build() async {
    final userId = ref.watch(
      authControllerProvider.select((async) => async.asData?.value.profile?.id),
    );
    if (userId == null) return const [];

    final repo = ref.watch(accountRepositoryProvider);
    _realtimeSub?.cancel();
    _realtimeSub = repo.watchAccountChanges(userId).listen((_) {
      _silentReload();
    });
    ref.onDispose(() => _realtimeSub?.cancel());

    return repo.fetchAccounts();
  }

  Future<void> _silentReload() async {
    try {
      final accounts = await ref.read(accountRepositoryProvider).fetchAccounts();
      state = AsyncData(accounts);
    } catch (_) {
      // Keep last known data if background realtime reload fails.
    }
  }

  Future<void> refresh({bool showLoading = false}) async {
    if (showLoading) {
      state = const AsyncLoading();
    }
    state = await AsyncValue.guard(
      () => ref.read(accountRepositoryProvider).fetchAccounts(),
    );
  }

  Future<BankAccount> openAccount({
    required AccountType type,
    required CurrencyCode currency,
    String? nickname,
  }) async {
    final account = await ref.read(accountRepositoryProvider).openAccount(
          type: type,
          currency: currency,
          nickname: nickname,
        );
    await refresh();
    return account;
  }

  Future<void> updateNickname({
    required String accountId,
    required String nickname,
  }) async {
    await ref.read(accountRepositoryProvider).updateNickname(
          accountId: accountId,
          nickname: nickname,
        );
    await refresh();
  }

  Future<void> setPrimaryAccount({required String accountId}) async {
    await ref.read(accountRepositoryProvider).setPrimaryAccount(
          accountId: accountId,
        );
    await refresh();
  }

  Future<void> freezeAccount({
    required String accountId,
    required String pin,
  }) async {
    await ref.read(accountRepositoryProvider).freezeAccount(
          accountId: accountId,
          pin: pin,
        );
    await refresh();
  }

  Future<void> unfreezeAccount({
    required String accountId,
    required String pin,
  }) async {
    await ref.read(accountRepositoryProvider).unfreezeAccount(
          accountId: accountId,
          pin: pin,
        );
    await refresh();
  }

  Future<void> closeAccount({
    required String accountId,
    required String pin,
  }) async {
    await ref.read(accountRepositoryProvider).closeAccount(
          accountId: accountId,
          pin: pin,
        );
    await refresh();
  }
}

final accountsProvider =
    AsyncNotifierProvider<AccountsNotifier, List<BankAccount>>(
  AccountsNotifier.new,
);

class SelectedAccountIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String accountId) {
    state = accountId;
  }
}

final selectedAccountIdProvider =
    NotifierProvider<SelectedAccountIdNotifier, String?>(
  SelectedAccountIdNotifier.new,
);

final selectedAccountProvider = Provider<BankAccount?>((ref) {
  final accounts = ref.watch(accountsProvider).asData?.value;
  if (accounts == null || accounts.isEmpty) return null;

  final selectedId = ref.watch(selectedAccountIdProvider);
  if (selectedId != null) {
    for (final account in accounts) {
      if (account.id == selectedId) return account;
    }
  }

  for (final account in accounts) {
    if (account.currency.code == 'USD') return account;
  }
  return accounts.first;
});

class BalanceHiddenNotifier extends Notifier<bool> {
  static const _storageKey = 'preference_hide_balance';

  @override
  bool build() {
    _loadFromStorage();
    return false;
  }

  Future<void> _loadFromStorage() async {
    try {
      final saved = await ref.read(secureStorageProvider).read(_storageKey);
      if (saved != null) {
        state = saved == 'true';
      }
    } catch (_) {}
  }

  void setHidden(bool hidden) {
    state = hidden;
    ref.read(secureStorageProvider).write(_storageKey, hidden ? 'true' : 'false');
  }

  void toggle() {
    setHidden(!state);
  }
}

final balanceHiddenProvider = NotifierProvider<BalanceHiddenNotifier, bool>(
  BalanceHiddenNotifier.new,
);

/// Multi-currency balance summary holding separated USD and KHR totals
/// without fake currency conversions.
class MultiCurrencyTotals {
  const MultiCurrencyTotals({
    required this.totalUsd,
    required this.totalKhr,
    required this.totalAvailableUsd,
    required this.totalAvailableKhr,
  });

  final Money totalUsd;
  final Money totalKhr;
  final Money totalAvailableUsd;
  final Money totalAvailableKhr;
}

final multiCurrencyTotalsProvider = Provider<MultiCurrencyTotals>((ref) {
  final accounts = ref.watch(accountsProvider).asData?.value ?? [];

  BigInt currentUsd = BigInt.zero;
  BigInt availableUsd = BigInt.zero;
  BigInt currentKhr = BigInt.zero;
  BigInt availableKhr = BigInt.zero;

  for (final acc in accounts) {
    if (acc.status == AccountStatus.closed) continue;
    if (acc.currency == CurrencyCode.usd) {
      currentUsd += acc.currentBalance.minorUnits;
      availableUsd += acc.effectiveAvailableBalance.minorUnits;
    } else if (acc.currency == CurrencyCode.khr) {
      currentKhr += acc.currentBalance.minorUnits;
      availableKhr += acc.effectiveAvailableBalance.minorUnits;
    }
  }

  return MultiCurrencyTotals(
    totalUsd: Money.fromMinorUnits(currentUsd, CurrencyCode.usd),
    totalKhr: Money.fromMinorUnits(currentKhr, CurrencyCode.khr),
    totalAvailableUsd: Money.fromMinorUnits(availableUsd, CurrencyCode.usd),
    totalAvailableKhr: Money.fromMinorUnits(availableKhr, CurrencyCode.khr),
  );
});

final monthlySummaryProvider = FutureProvider<MonthlySummary>((ref) async {
  final txRepo = ref.watch(transactionRepositoryProvider);

  final sub = txRepo.watchTransactionChanges().listen((_) {
    ref.invalidateSelf();
  });
  ref.onDispose(sub.cancel);

  final now = DateTime.now();
  final startOfMonth = DateTime(now.year, now.month, 1);
  final endOfMonth = DateTime(now.year, now.month + 1, 1);

  final transactions = await txRepo.fetchTransactions(
    filter: TransactionFilter(
      customStartDate: startOfMonth,
      customEndDate: endOfMonth,
    ),
    limit: 200,
    offset: 0,
  );

  BigInt incomeUsd = BigInt.zero;
  BigInt expenseUsd = BigInt.zero;
  BigInt incomeKhr = BigInt.zero;
  BigInt expenseKhr = BigInt.zero;

  final weeklyUsdIncome = List.filled(4, BigInt.zero);
  final weeklyUsdExpense = List.filled(4, BigInt.zero);
  final weeklyKhrIncome = List.filled(4, BigInt.zero);
  final weeklyKhrExpense = List.filled(4, BigInt.zero);

  for (final tx in transactions) {
    if (tx.status != TransactionStatus.success) continue;

    final isIncoming = tx.isIncomingFor(null);

    final day = tx.createdAt.day;
    final weekIdx = ((day - 1) ~/ 7).clamp(0, 3);

    if (tx.currency == CurrencyCode.usd) {
      if (isIncoming) {
        incomeUsd += tx.amount.minorUnits;
        weeklyUsdIncome[weekIdx] += tx.amount.minorUnits;
      } else {
        expenseUsd += tx.amount.minorUnits;
        weeklyUsdExpense[weekIdx] += tx.amount.minorUnits;
      }
    } else {
      if (isIncoming) {
        incomeKhr += tx.amount.minorUnits;
        weeklyKhrIncome[weekIdx] += tx.amount.minorUnits;
      } else {
        expenseKhr += tx.amount.minorUnits;
        weeklyKhrExpense[weekIdx] += tx.amount.minorUnits;
      }
    }
  }

  final weeklyBarsUsd = List.generate(4, (i) {
    return WeeklyBarData(
      weekNumber: i + 1,
      label: 'W${i + 1}',
      incomeMinor: weeklyUsdIncome[i],
      expenseMinor: weeklyUsdExpense[i],
    );
  });

  final weeklyBarsKhr = List.generate(4, (i) {
    return WeeklyBarData(
      weekNumber: i + 1,
      label: 'W${i + 1}',
      incomeMinor: weeklyKhrIncome[i],
      expenseMinor: weeklyKhrExpense[i],
    );
  });

  return MonthlySummary(
    year: now.year,
    month: now.month,
    incomeUsd: Money.fromMinorUnits(incomeUsd, CurrencyCode.usd),
    expenseUsd: Money.fromMinorUnits(expenseUsd, CurrencyCode.usd),
    incomeKhr: Money.fromMinorUnits(incomeKhr, CurrencyCode.khr),
    expenseKhr: Money.fromMinorUnits(expenseKhr, CurrencyCode.khr),
    weeklyBarsUsd: weeklyBarsUsd,
    weeklyBarsKhr: weeklyBarsKhr,
  );
});

class RecentTransactionsNotifier extends AsyncNotifier<List<BankTransaction>> {
  StreamSubscription<void>? _realtimeSub;

  @override
  Future<List<BankTransaction>> build() async {
    final accountId = ref.watch(
      selectedAccountProvider.select((account) => account?.id),
    );
    if (accountId == null) return const [];

    final repo = ref.watch(transactionRepositoryProvider);
    _realtimeSub?.cancel();
    _realtimeSub = repo.watchTransactionChanges().listen((_) {
      _silentReload(accountId);
    });
    ref.onDispose(() => _realtimeSub?.cancel());

    return repo.fetchRecentTransactions(accountId: accountId, limit: 5);
  }

  Future<void> _silentReload(String accountId) async {
    try {
      final items = await ref
          .read(transactionRepositoryProvider)
          .fetchRecentTransactions(accountId: accountId, limit: 5);
      state = AsyncData(items);
    } catch (_) {
      // Preserve last known transactions if background reload fails.
    }
  }

  Future<void> refresh({bool showLoading = false}) async {
    final accountId = ref.read(selectedAccountProvider)?.id;
    if (accountId == null) {
      state = const AsyncData([]);
      return;
    }
    if (showLoading) {
      state = const AsyncLoading();
    }
    state = await AsyncValue.guard(
      () => ref
          .read(transactionRepositoryProvider)
          .fetchRecentTransactions(accountId: accountId, limit: 5),
    );
  }
}

final recentTransactionsProvider =
    AsyncNotifierProvider<RecentTransactionsNotifier, List<BankTransaction>>(
  RecentTransactionsNotifier.new,
);

