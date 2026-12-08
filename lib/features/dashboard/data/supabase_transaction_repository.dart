import 'dart:async';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/domain/transaction_repository.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseTransactionRepository implements TransactionRepository {
  SupabaseTransactionRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  }) async {
    return fetchTransactions(
      filter: TransactionFilter(accountId: accountId),
      limit: limit,
      offset: 0,
    );
  }

  @override
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  }) async {
    var query = _client.from('transactions').select(
          'id, account_id, from_account, to_account, amount, amount_minor, currency, type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor, created_at',
        );

    final accountId = filter.accountId?.trim();
    if (accountId != null && accountId.isNotEmpty) {
      query = query.or(
        'from_account.eq.$accountId,to_account.eq.$accountId,account_id.eq.$accountId',
      );
    }
    if (filter.currency != null) {
      query = query.eq('currency', filter.currency!.code);
    }
    if (filter.type != null) {
      query = query.eq('type', filter.type!.toRaw());
    }
    if (filter.status != null) {
      query = query.eq('status', filter.status!.name);
    }
    final startDate = filter.effectiveStartDate;
    if (startDate != null) {
      query = query.gte('created_at', startDate.toIso8601String());
    }
    final endDate = filter.effectiveEndDate;
    if (endDate != null) {
      query = query.lte('created_at', endDate.toIso8601String());
    }
    if (filter.minAmountMinor != null) {
      query = query.gte('amount_minor', filter.minAmountMinor!.toInt());
    }
    if (filter.maxAmountMinor != null) {
      query = query.lte('amount_minor', filter.maxAmountMinor!.toInt());
    }
    final search = filter.searchQuery?.trim();
    if (search != null && search.isNotEmpty) {
      query = query.or(
        'note.ilike.%$search%,counterparty_name.ilike.%$search%,reference.ilike.%$search%,counterparty_account.ilike.%$search%',
      );
    }

    final rows = await query
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return (rows as List<dynamic>)
        .map((row) => BankTransaction.fromMap(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async {
    final response = await _client.rpc(
      'mock_deposit',
      params: {
        'p_account_id': accountId,
        'p_amount_minor': amount.minorUnits.toInt(),
        'p_note': note,
      },
    );

    return BankTransaction.fromMap(
      Map<String, dynamic>.from(response as Map),
    );
  }

  @override
  Future<BankTransaction> mockTransfer({
    required String fromAccountId,
    required String toAccount,
    required Money amount,
    String? counterpartyName,
    String? reference,
    String? note,
  }) async {
    final response = await _client.rpc(
      'mock_transfer',
      params: {
        'p_from_account_id': fromAccountId,
        'p_to_account': toAccount,
        'p_amount_minor': amount.minorUnits.toInt(),
        'p_counterparty_name': counterpartyName,
        'p_reference': reference,
        'p_note': note,
      },
    );

    return BankTransaction.fromMap(
      Map<String, dynamic>.from(response as Map),
    );
  }

  @override
  Stream<void> watchTransactionChanges() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const Stream.empty();

    late final StreamController<void> controller;
    late final RealtimeChannel channel;

    controller = StreamController<void>(
      onListen: () {
        channel = _client
            .channel('public:transactions:$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'transactions',
              callback: (_) {
                if (!controller.isClosed) {
                  controller.add(null);
                }
              },
            )
            .subscribe();
      },
      onCancel: () async {
        await _client.removeChannel(channel);
      },
    );

    return controller.stream;
  }
}

class EmptyTransactionRepository implements TransactionRepository {
  const EmptyTransactionRepository();

  @override
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  }) async =>
      const [];

  @override
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  }) async =>
      const [];

  @override
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<BankTransaction> mockTransfer({
    required String fromAccountId,
    required String toAccount,
    required Money amount,
    String? counterpartyName,
    String? reference,
    String? note,
  }) async {
    throw UnimplementedError();
  }

  @override
  Stream<void> watchTransactionChanges() => const Stream.empty();
}

