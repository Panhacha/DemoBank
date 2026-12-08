import 'dart:async';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_failure.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAccountRepository implements AccountRepository {
  SupabaseAccountRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<BankAccount>> fetchAccounts() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];

    final rows = await _client
        .from('accounts')
        .select(
          'id, user_id, account_number, account_no, nickname, type, currency, balance, balance_minor, available_balance_minor, status, is_primary, created_at',
        )
        .eq('user_id', userId)
        .order('is_primary', ascending: false)
        .order('created_at', ascending: true);

    return (rows as List<dynamic>)
        .map((row) => BankAccount.fromMap(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Stream<void> watchAccountChanges(String userId) {
    late final StreamController<void> controller;
    late final RealtimeChannel channel;

    controller = StreamController<void>(
      onListen: () {
        channel = _client
            .channel('public:accounts:$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'accounts',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'user_id',
                value: userId,
              ),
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

  @override
  Future<BankAccount> openAccount({
    required AccountType type,
    required CurrencyCode currency,
    String? nickname,
  }) async {
    try {
      final res = await _client.rpc(
        'create_account',
        params: {
          'p_type': type.value,
          'p_currency': currency.code,
          if (nickname != null && nickname.trim().isNotEmpty)
            'p_nickname': nickname.trim(),
        },
      );
      return BankAccount.fromMap(Map<String, dynamic>.from(res as Map));
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> updateNickname({
    required String accountId,
    required String nickname,
  }) async {
    try {
      await _client.rpc(
        'update_account_nickname',
        params: {
          'p_account_id': accountId,
          'p_nickname': nickname.trim(),
        },
      );
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> setPrimaryAccount({required String accountId}) async {
    try {
      await _client.rpc(
        'set_primary_account',
        params: {'p_account_id': accountId},
      );
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> freezeAccount({
    required String accountId,
    required String pin,
  }) async {
    try {
      await _client.rpc(
        'freeze_account',
        params: {
          'p_account_id': accountId,
          'p_pin': pin,
        },
      );
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> unfreezeAccount({
    required String accountId,
    required String pin,
  }) async {
    try {
      await _client.rpc(
        'unfreeze_account',
        params: {
          'p_account_id': accountId,
          'p_pin': pin,
        },
      );
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> closeAccount({
    required String accountId,
    required String pin,
  }) async {
    try {
      await _client.rpc(
        'close_account',
        params: {
          'p_account_id': accountId,
          'p_pin': pin,
        },
      );
    } catch (error) {
      throw _mapError(error);
    }
  }

  AccountFailure _mapError(Object error) {
    if (error is PostgrestException) {
      final msg = error.message.toUpperCase();
      if (msg.contains('WRONG_PIN')) {
        return const AccountFailure(AccountFailureCode.wrongPin);
      }
      if (msg.contains('ACCOUNT_BALANCE_POSITIVE')) {
        return const AccountFailure(AccountFailureCode.positiveBalance);
      }
      if (msg.contains('ACCOUNT_ALREADY_CLOSED')) {
        return const AccountFailure(AccountFailureCode.alreadyClosed);
      }
      if (msg.contains('ACCOUNT_NOT_ACTIVE')) {
        return const AccountFailure(AccountFailureCode.notActive);
      }
      if (msg.contains('ACCOUNT_NOT_FROZEN')) {
        return const AccountFailure(AccountFailureCode.notFrozen);
      }
      if (msg.contains('ACCOUNT_NOT_FOUND')) {
        return const AccountFailure(AccountFailureCode.notFound);
      }
    }
    return AccountFailure(AccountFailureCode.unknown, error.toString());
  }
}

class EmptyAccountRepository implements AccountRepository {
  const EmptyAccountRepository();

  @override
  Future<List<BankAccount>> fetchAccounts() async => const [];

  @override
  Stream<void> watchAccountChanges(String userId) => const Stream.empty();

  @override
  Future<BankAccount> openAccount({
    required AccountType type,
    required CurrencyCode currency,
    String? nickname,
  }) async {
    throw const AccountFailure(AccountFailureCode.network);
  }

  @override
  Future<void> updateNickname({
    required String accountId,
    required String nickname,
  }) async {}

  @override
  Future<void> setPrimaryAccount({required String accountId}) async {}

  @override
  Future<void> freezeAccount({
    required String accountId,
    required String pin,
  }) async {}

  @override
  Future<void> unfreezeAccount({
    required String accountId,
    required String pin,
  }) async {}

  @override
  Future<void> closeAccount({
    required String accountId,
    required String pin,
  }) async {}
}
