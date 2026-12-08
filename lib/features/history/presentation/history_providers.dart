import 'dart:async';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final historyFilterProvider =
    NotifierProvider<HistoryFilterNotifier, TransactionFilter>(
  HistoryFilterNotifier.new,
);

class HistoryFilterNotifier extends Notifier<TransactionFilter> {
  @override
  TransactionFilter build() => const TransactionFilter();

  void update(TransactionFilter Function(TransactionFilter current) updater) {
    state = updater(state);
  }

  void reset() {
    state = const TransactionFilter();
  }
}

class HistoryState {
  const HistoryState({
    required this.transactions,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasMore,
    this.errorMessage,
  });

  final List<BankTransaction> transactions;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String? errorMessage;

  HistoryState copyWith({
    List<BankTransaction>? transactions,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HistoryState(
      transactions: transactions ?? this.transactions,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class TransactionDateGroup {
  const TransactionDateGroup({
    required this.date,
    required this.transactions,
  });

  final DateTime date;
  final List<BankTransaction> transactions;

  bool get isToday {
    final now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  bool get isYesterday {
    final yest = DateTime.now().subtract(const Duration(days: 1));
    return date.year == yest.year &&
        date.month == yest.month &&
        date.day == yest.day;
  }
}

final historyControllerProvider =
    AsyncNotifierProvider<HistoryController, HistoryState>(
  HistoryController.new,
);

final historyGroupsProvider = Provider<List<TransactionDateGroup>>((ref) {
  final historyState = ref.watch(historyControllerProvider).asData?.value;
  if (historyState == null || historyState.transactions.isEmpty) {
    return const [];
  }

  final map = <DateTime, List<BankTransaction>>{};
  for (final tx in historyState.transactions) {
    final key = DateTime(
      tx.createdAt.year,
      tx.createdAt.month,
      tx.createdAt.day,
    );
    map.putIfAbsent(key, () => []).add(tx);
  }

  final sortedKeys = map.keys.toList()..sort((a, b) => b.compareTo(a));
  return sortedKeys
      .map((k) => TransactionDateGroup(date: k, transactions: map[k]!))
      .toList();
});

class HistoryController extends AsyncNotifier<HistoryState> {
  static const int _pageSize = 20;
  StreamSubscription<void>? _changesSub;

  @override
  Future<HistoryState> build() async {
    final repo = ref.watch(transactionRepositoryProvider);
    final filter = ref.watch(historyFilterProvider);

    _changesSub?.cancel();
    _changesSub = repo.watchTransactionChanges().listen((_) {
      refresh();
    });
    ref.onDispose(() {
      _changesSub?.cancel();
    });

    try {
      final items = await repo.fetchTransactions(
        filter: filter,
        limit: _pageSize,
        offset: 0,
      );
      return HistoryState(
        transactions: items,
        isLoading: false,
        isLoadingMore: false,
        hasMore: items.length >= _pageSize,
      );
    } catch (e) {
      return HistoryState(
        transactions: const [],
        isLoading: false,
        isLoadingMore: false,
        hasMore: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> refresh() async {
    final repo = ref.read(transactionRepositoryProvider);
    final filter = ref.read(historyFilterProvider);
    try {
      final items = await repo.fetchTransactions(
        filter: filter,
        limit: _pageSize,
        offset: 0,
      );
      state = AsyncData(
        HistoryState(
          transactions: items,
          isLoading: false,
          isLoadingMore: false,
          hasMore: items.length >= _pageSize,
        ),
      );
    } catch (e) {
      final current = state.asData?.value;
      if (current != null) {
        state = AsyncData(current.copyWith(errorMessage: e.toString()));
      }
    }
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || current.isLoadingMore || !current.hasMore) return;

    state = AsyncData(current.copyWith(isLoadingMore: true, clearError: true));
    final repo = ref.read(transactionRepositoryProvider);
    final filter = ref.read(historyFilterProvider);

    try {
      final more = await repo.fetchTransactions(
        filter: filter,
        limit: _pageSize,
        offset: current.transactions.length,
      );
      state = AsyncData(
        current.copyWith(
          transactions: [...current.transactions, ...more],
          isLoadingMore: false,
          hasMore: more.length >= _pageSize,
        ),
      );
    } catch (e) {
      state = AsyncData(
        current.copyWith(
          isLoadingMore: false,
          errorMessage: e.toString(),
        ),
      );
    }
  }

  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async {
    final repo = ref.read(transactionRepositoryProvider);
    final tx = await repo.mockDeposit(
      accountId: accountId,
      amount: amount,
      note: note,
    );
    await refresh();
    return tx;
  }

  Future<BankTransaction> mockTransfer({
    required String fromAccountId,
    required String toAccount,
    required Money amount,
    String? counterpartyName,
    String? reference,
    String? note,
  }) async {
    final repo = ref.read(transactionRepositoryProvider);
    final tx = await repo.mockTransfer(
      fromAccountId: fromAccountId,
      toAccount: toAccount,
      amount: amount,
      counterpartyName: counterpartyName,
      reference: reference,
      note: note,
    );
    await refresh();
    return tx;
  }
}

