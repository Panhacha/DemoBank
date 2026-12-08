import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/savings/domain/savings_account_summary.dart';
import 'package:demo_bank_app/features/savings/domain/savings_product.dart';

/// Result returned when simulating DEMO interest payout on a savings account.
class SimulatedInterestResult {
  const SimulatedInterestResult({
    required this.credited,
    required this.newBalance,
    required this.reference,
  });

  final Money credited;
  final Money newBalance;
  final String reference;
}

/// Abstract repository for Module 4 Phase 1 (Savings Accounts).
/// All balance mutations happen server-side via atomic Postgres RPCs.
abstract class SavingsRepository {
  Future<List<SavingsProduct>> fetchProducts();

  Future<List<SavingsAccountSummary>> fetchSavingsAccounts();

  Future<SavingsAccountSummary?> fetchSavingsAccountDetail(String accountId);

  Future<List<BankTransaction>> fetchInterestHistory(String accountId);

  Future<SavingsAccountSummary> openSavingsAccount({
    required String productId,
    required Money initialDeposit,
    required String fromAccountId,
    required String pin,
    required String idempotencyKey,
    String? nickname,
  });

  /// DEMO-ONLY: triggers `simulate_savings_interest` RPC for learning/testing.
  Future<SimulatedInterestResult> simulateDemoInterestPayout({
    required String accountId,
    required CurrencyCode currency,
    int days = 30,
  });

  Stream<void> watchSavingsChanges();
}

class EmptySavingsRepository implements SavingsRepository {
  const EmptySavingsRepository();

  @override
  Future<List<SavingsProduct>> fetchProducts() async => const [];

  @override
  Future<List<SavingsAccountSummary>> fetchSavingsAccounts() async => const [];

  @override
  Future<SavingsAccountSummary?> fetchSavingsAccountDetail(
    String accountId,
  ) async => null;

  @override
  Future<List<BankTransaction>> fetchInterestHistory(String accountId) async =>
      const [];

  @override
  Future<SavingsAccountSummary> openSavingsAccount({
    required String productId,
    required Money initialDeposit,
    required String fromAccountId,
    required String pin,
    required String idempotencyKey,
    String? nickname,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Future<SimulatedInterestResult> simulateDemoInterestPayout({
    required String accountId,
    required CurrencyCode currency,
    int days = 30,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Stream<void> watchSavingsChanges() => const Stream.empty();
}

