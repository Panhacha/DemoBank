import 'dart:async';
import 'dart:io';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_repository.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAutoSaveRepository implements AutoSaveRepository {
  SupabaseAutoSaveRepository(this._client);

  final SupabaseClient _client;

  static const _ruleSelect =
      'id, user_id, goal_id, from_account_id, type, amount_minor, percent_bp, '
      'frequency, next_run_at, status, last_run_at, last_status, last_reason, '
      'max_per_run_minor, min_source_balance_minor, created_at, '
      'savings_goals!inner(id, name, currency), '
      'accounts!inner(id, account_no, account_number, nickname, currency)';

  @override
  Future<List<AutoSaveRule>> fetchRules() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];

    try {
      final rows = await _client
          .from('auto_save_rules')
          .select(_ruleSelect)
          .eq('user_id', userId)
          .neq('status', 'cancelled')
          .order('created_at', ascending: false);

      return (rows as List<dynamic>)
          .map(
            (r) => AutoSaveRule.fromMap(Map<String, dynamic>.from(r as Map)),
          )
          .toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<List<AutoSaveRun>> fetchRuns({String? ruleId}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];

    try {
      var query = _client
          .from('auto_save_runs')
          .select(
            'id, rule_id, goal_id, from_account_id, trigger_tx_id, amount_minor, '
            'currency, status, reason, created_at, '
            'savings_goals!inner(name), auto_save_rules!inner(type)',
          )
          .eq('user_id', userId);

      if (ruleId != null && ruleId.isNotEmpty) {
        query = query.eq('rule_id', ruleId);
      }

      final rows = await query.order('created_at', ascending: false).limit(100);
      return (rows as List<dynamic>)
          .map((r) => AutoSaveRun.fromMap(Map<String, dynamic>.from(r as Map)))
          .toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<AutoSaveRule> upsertRule({
    String? ruleId,
    required String goalId,
    required String fromAccountId,
    required AutoSaveType type,
    required Money amount,
    int percentBp = 0,
    AutoSaveFrequency frequency = AutoSaveFrequency.monthly,
    DateTime? nextRunAt,
    Money? maxPerRun,
    required Money minSourceBalance,
    String? pin,
  }) async {
    try {
      if (pin != null) {
        final pinOk = await _client.rpc('verify_pin', params: {'p_pin': pin});
        if (pinOk != true) {
          throw const SavingsFailure(SavingsFailureCode.invalidPin);
        }
      }

      final res = await _client.rpc(
        'upsert_auto_save_rule',
        params: {
          'p_rule_id': ruleId,
          'p_goal_id': goalId,
          'p_from_account_id': fromAccountId,
          'p_type': type.wire,
          'p_amount_minor': amount.minorUnits.toInt(),
          'p_percent_bp': percentBp,
          'p_frequency': frequency.wire,
          'p_next_run_at': nextRunAt?.toUtc().toIso8601String(),
          'p_max_per_run_minor': maxPerRun?.minorUnits.toInt(),
          'p_min_source_balance_minor': minSourceBalance.minorUnits.toInt(),
        },
      );

      return AutoSaveRule.fromMap(Map<String, dynamic>.from(res as Map));
    } on SavingsFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<AutoSaveRule> setRuleStatus({
    required String ruleId,
    required AutoSaveStatus status,
  }) async {
    try {
      final res = await _client.rpc(
        'set_auto_save_status',
        params: {
          'p_rule_id': ruleId,
          'p_status': status.wire,
        },
      );
      return AutoSaveRule.fromMap(Map<String, dynamic>.from(res as Map));
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<AutoSaveRunResult> runRuleNow({
    required String ruleId,
    required CurrencyCode currency,
    required String idempotencyKey,
  }) async {
    try {
      final res = await _client.rpc(
        'run_my_auto_save_rule',
        params: {
          'p_rule_id': ruleId,
          'p_idempotency_key': idempotencyKey,
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      return AutoSaveRunResult(
        status: AutoSaveRunStatus.fromWireOrNull(map['status'] as String?) ??
            AutoSaveRunStatus.skipped,
        amount: Money.fromMinorUnits(
          BigInt.from((map['amount_minor'] as num?)?.toInt() ?? 0),
          currency,
        ),
        reason: map['reason']?.toString(),
        completedNow: map['completed_now'] == true,
      );
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Stream<void> watchAutoSaveChanges() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const Stream.empty();

    late final StreamController<void> controller;
    late final RealtimeChannel channel;

    controller = StreamController<void>(
      onListen: () {
        channel = _client
            .channel('public:auto_save:$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'auto_save_rules',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'user_id',
                value: userId,
              ),
              callback: (_) {
                if (!controller.isClosed) controller.add(null);
              },
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'auto_save_runs',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'user_id',
                value: userId,
              ),
              callback: (_) {
                if (!controller.isClosed) controller.add(null);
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
    if (msg.contains('AUTO_SAVE_RULE_NOT_FOUND')) {
      return const SavingsFailure(SavingsFailureCode.autoSaveRuleNotFound);
    }
    if (msg.contains('AUTO_SAVE_RULE_NOT_ACTIVE')) {
      return const SavingsFailure(SavingsFailureCode.autoSaveRuleNotActive);
    }
    if (msg.contains('INVALID_PERCENT')) {
      return const SavingsFailure(SavingsFailureCode.invalidPercent);
    }
    if (msg.contains('INVALID_ROUND_UP_STEP')) {
      return const SavingsFailure(SavingsFailureCode.invalidRoundUpStep);
    }
    if (msg.contains('ROUND_UP_RUNS_ON_SPENDING')) {
      return const SavingsFailure(SavingsFailureCode.roundUpRunsOnSpending);
    }
    if (msg.contains('GOAL_NOT_FOUND')) {
      return const SavingsFailure(SavingsFailureCode.goalNotFound);
    }
    if (msg.contains('GOAL_NOT_ACTIVE')) {
      return const SavingsFailure(SavingsFailureCode.goalNotActive);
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
    if (msg.contains('INVALID_AMOUNT')) {
      return const SavingsFailure(SavingsFailureCode.invalidAmount);
    }
    return SavingsFailure(SavingsFailureCode.unknown, details: error.message);
  }
}

