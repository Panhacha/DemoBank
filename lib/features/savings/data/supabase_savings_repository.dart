import 'dart:async';
import 'dart:io';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/savings/domain/savings_account_summary.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/domain/savings_product.dart';
import 'package:demo_bank_app/features/savings/domain/savings_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed implementation of [SavingsRepository].
///
/// Never mutates balances on the client; every financial action goes through
/// SECURITY DEFINER Postgres RPCs with idempotency keys.
class SupabaseSavingsRepository implements SavingsRepository {
  SupabaseSavingsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SavingsProduct>> fetchProducts() async {
    try {
      final rows = await _client
          .from('savings_products')
          .select(
            'id, code, name_km, name_en, currency, annual_rate_bp, min_opening_minor, min_balance_minor, interest_payout, is_active',
          )
          .eq('is_active', true)
          .order('currency', ascending: true)
          .order('annual_rate_bp', ascending: false);

      return (rows as List<dynamic>)
          .map((row) => SavingsProduct.fromMap(Map<String, dynamic>.from(row as Map)))
          .toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<List<SavingsAccountSummary>> fetchSavingsAccounts() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];

    try {
      final rows = await _client
          .from('savings_accounts')
          .select(
            'account_id, product_id, opened_at, accrued_interest_minor, last_interest_at, last_payout_at, '
            'accounts!inner(id, user_id, account_number, account_no, nickname, type, currency, balance, balance_minor, available_balance_minor, status, is_primary, created_at), '
            'savings_products!inner(id, code, name_km, name_en, currency, annual_rate_bp, min_opening_minor, min_balance_minor, interest_payout, is_active)',
          )
          .eq('accounts.user_id', userId)
          .order('opened_at', ascending: false);

      return (rows as List<dynamic>)
          .map(
            (row) => SavingsAccountSummary.fromJoinedMap(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<SavingsAccountSummary?> fetchSavingsAccountDetail(
    String accountId,
  ) async {
    try {
      final row = await _client
          .from('savings_accounts')
          .select(
            'account_id, product_id, opened_at, accrued_interest_minor, last_interest_at, last_payout_at, '
            'accounts!inner(id, user_id, account_number, account_no, nickname, type, currency, balance, balance_minor, available_balance_minor, status, is_primary, created_at), '
            'savings_products!inner(id, code, name_km, name_en, currency, annual_rate_bp, min_opening_minor, min_balance_minor, interest_payout, is_active)',
          )
          .eq('account_id', accountId)
          .maybeSingle();

      if (row == null) return null;
      return SavingsAccountSummary.fromJoinedMap(Map<String, dynamic>.from(row));
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<List<BankTransaction>> fetchInterestHistory(String accountId) async {
    try {
      final rows = await _client
          .from('transactions')
          .select(
            'id, account_id, from_account, to_account, amount, amount_minor, currency, type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor, created_at',
          )
          .eq('account_id', accountId)
          .eq('type', 'interest')
          .order('created_at', ascending: false)
          .limit(50);

      return (rows as List<dynamic>)
          .map((row) => BankTransaction.fromMap(Map<String, dynamic>.from(row as Map)))
          .toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<SavingsAccountSummary> openSavingsAccount({
    required String productId,
    required Money initialDeposit,
    required String fromAccountId,
    required String pin,
    required String idempotencyKey,
    String? nickname,
  }) async {
    try {
      // 1. Verify PIN server-side (never log PIN)
      final pinOk = await _client.rpc('verify_pin', params: {'p_pin': pin});
      if (pinOk != true) {
        throw const SavingsFailure(SavingsFailureCode.invalidPin);
      }

      // 2. Call atomic open_savings_account RPC with idempotency key
      final res = await _client.rpc(
        'open_savings_account',
        params: {
          'p_product_id': productId,
          'p_initial_deposit_minor': initialDeposit.minorUnits.toInt(),
          'p_from_account_id': fromAccountId,
          'p_idempotency_key': idempotencyKey,
          if (nickname != null && nickname.trim().isNotEmpty)
            'p_nickname': nickname.trim(),
        },
      );

      return SavingsAccountSummary.fromOpenRpcResponse(
        Map<String, dynamic>.from(res as Map),
      );
    } on SavingsFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    } catch (error) {
      throw SavingsFailure(SavingsFailureCode.unknown, details: error.toString());
    }
  }

  @override
  Future<SimulatedInterestResult> simulateDemoInterestPayout({
    required String accountId,
    required CurrencyCode currency,
    int days = 30,
  }) async {
    try {
      final res = await _client.rpc(
        'simulate_savings_interest',
        params: {
          'p_account_id': accountId,
          'p_days': days,
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      return SimulatedInterestResult(
        credited: Money.fromMinorUnits(
          BigInt.from((map['credited_minor'] as num?)?.toInt() ?? 0),
          currency,
        ),
        newBalance: Money.fromMinorUnits(
          BigInt.from((map['new_balance_minor'] as num?)?.toInt() ?? 0),
          currency,
        ),
        reference: (map['reference'] as String?) ?? '',
      );
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Stream<void> watchSavingsChanges() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const Stream.empty();

    late final StreamController<void> controller;
    late final RealtimeChannel channel;

    controller = StreamController<void>(
      onListen: () {
        channel = _client
            .channel('public:savings_accounts:$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'savings_accounts',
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

  SavingsFailure _mapPostgrest(PostgrestException error) {
    final msg = error.message.toUpperCase();
    if (msg.contains('UNAUTHORIZED')) {
      return const SavingsFailure(SavingsFailureCode.unauthorized);
    }
    if (msg.contains('PIN_LOCKED')) {
      return const SavingsFailure(SavingsFailureCode.pinLocked);
    }
    if (msg.contains('PIN_NOT_SET')) {
      return const SavingsFailure(SavingsFailureCode.pinNotSet);
    }
    if (msg.contains('INVALID_PIN') || msg.contains('WRONG_PIN')) {
      return const SavingsFailure(SavingsFailureCode.invalidPin);
    }
    if (msg.contains('PRODUCT_NOT_FOUND')) {
      return const SavingsFailure(SavingsFailureCode.productNotFound);
    }
    if (msg.contains('SOURCE_ACCOUNT_NOT_FOUND')) {
      return const SavingsFailure(SavingsFailureCode.sourceAccountNotFound);
    }
    if (msg.contains('SOURCE_ACCOUNT_FROZEN') || msg.contains('ACCOUNT_FROZEN')) {
      return const SavingsFailure(SavingsFailureCode.sourceAccountFrozen);
    }
    if (msg.contains('CURRENCY_MISMATCH')) {
      return const SavingsFailure(SavingsFailureCode.currencyMismatch);
    }
    if (msg.contains('BELOW_MIN_OPENING_DEPOSIT')) {
      return const SavingsFailure(SavingsFailureCode.belowMinOpeningDeposit);
    }
    if (msg.contains('BELOW_MIN_BALANCE')) {
      return const SavingsFailure(SavingsFailureCode.belowMinBalance);
    }
    if (msg.contains('INSUFFICIENT_FUNDS')) {
      return const SavingsFailure(SavingsFailureCode.insufficientFunds);
    }
    if (msg.contains('INVALID_AMOUNT')) {
      return const SavingsFailure(SavingsFailureCode.invalidAmount);
    }
    return SavingsFailure(SavingsFailureCode.unknown, details: error.message);
  }
}

