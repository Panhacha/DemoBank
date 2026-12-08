import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';

/// Repository contract for transactions, mock operations, and Realtime updates.
///
/// Clients never insert/update/delete `transactions` directly.
/// Money-changing operations are executed atomically via Postgres RPC functions.
abstract class TransactionRepository {
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  });

  /// Fetches transactions with flexible filtering and pagination.
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  });

  /// Simulates a deposit into an account via RPC (atomic balance increment & immutable log).
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  });

  /// Simulates a transfer between accounts via RPC (atomic debit & ledger update).
  Future<BankTransaction> mockTransfer({
    required String fromAccountId,
    required String toAccount,
    required Money amount,
    String? counterpartyName,
    String? reference,
    String? note,
  });

  /// Emits whenever a relevant transaction row changes in Realtime.
  Stream<void> watchTransactionChanges();
}

