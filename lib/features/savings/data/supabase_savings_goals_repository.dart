import 'dart:async';
import 'dart:io';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goal.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goals_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed implementation of [SavingsGoalsRepository].
///
/// Enforces server-side PIN verification for sensitive actions (withdrawals to
/// another account, cancelling a goal with balance) and delegates every balance
/// or earmark mutation to SECURITY DEFINER Postgres RPCs with idempotency keys.
class SupabaseSavingsGoalsRepository implements SavingsGoalsRepository {
  SupabaseSavingsGoalsRepository(this._client);

  final SupabaseClient _client;

  static const _goalSelect =
      'id, user_id, account_id, name, icon, color, target_minor, saved_minor, '
      'currency, deadline, status, created_at, completed_at, '
      'accounts!inner(id, account_no, account_number, nickname, balance_minor)';

  @override
  Future<List<SavingsGoal>> fetchGoals({String? accountId}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];

    try {
      var query = _client
          .from('savings_goals')
          .select(_goalSelect)
          .eq('user_id', userId);

      if (accountId != null && accountId.isNotEmpty) {
        query = query.eq('account_id', accountId);
      }

      final rows = await query.order('created_at', ascending: false);
      return (rows as List<dynamic>)
          .map((row) => SavingsGoal.fromMap(Map<String, dynamic>.from(row as Map)))
          .toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<SavingsGoal?> fetchGoalDetail(String goalId) async {
    try {
      final row = await _client
          .from('savings_goals')
          .select(_goalSelect)
          .eq('id', goalId)
          .maybeSingle();

      if (row == null) return null;
      return SavingsGoal.fromMap(Map<String, dynamic>.from(row));
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<List<GoalEntry>> fetchGoalEntries(
    String goalId, {
    required CurrencyCode currency,
  }) async {
    try {
      final rows = await _client
          .from('goal_entries')
          .select(
            'id, goal_id, type, amount_minor, balance_after_minor, '
            'source_account_id, note, idempotency_key, created_at',
          )
          .eq('goal_id', goalId)
          .order('created_at', ascending: false)
          .limit(100);

      return (rows as List<dynamic>)
          .map(
            (row) => GoalEntry.fromMap(
              Map<String, dynamic>.from(row as Map),
              currency,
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
  Future<SavingsGoal> createGoal({
    required String accountId,
    required String name,
    required Money target,
    DateTime? deadline,
    required String icon,
    required String colorHex,
  }) async {
    try {
      final res = await _client.rpc(
        'create_goal',
        params: {
          'p_account_id': accountId,
          'p_name': name.trim(),
          'p_target_minor': target.minorUnits.toInt(),
          'p_deadline': deadline != null ? _formatIsoDate(deadline) : null,
          'p_icon': icon,
          'p_color': colorHex,
        },
      );
      return SavingsGoal.fromMap(Map<String, dynamic>.from(res as Map));
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<GoalOperationResult> depositToGoal({
    required String goalId,
    required String fromAccountId,
    required Money amount,
    required String idempotencyKey,
    String? note,
  }) async {
    try {
      final res = await _client.rpc(
        'goal_deposit',
        params: {
          'p_goal_id': goalId,
          'p_from_account_id': fromAccountId,
          'p_amount_minor': amount.minorUnits.toInt(),
          'p_idempotency_key': idempotencyKey,
          if (note != null && note.trim().isNotEmpty) 'p_note': note.trim(),
        },
      );
      return _parseOperationResult(Map<String, dynamic>.from(res as Map));
    } on SavingsFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<GoalOperationResult> withdrawFromGoal({
    required String goalId,
    required String toAccountId,
    required Money amount,
    required String idempotencyKey,
    String? pin,
    String? note,
  }) async {
    try {
      if (pin != null) {
        final pinOk = await _client.rpc('verify_pin', params: {'p_pin': pin});
        if (pinOk != true) {
          throw const SavingsFailure(SavingsFailureCode.invalidPin);
        }
      }

      final res = await _client.rpc(
        'goal_withdraw',
        params: {
          'p_goal_id': goalId,
          'p_to_account_id': toAccountId,
          'p_amount_minor': amount.minorUnits.toInt(),
          'p_idempotency_key': idempotencyKey,
          if (note != null && note.trim().isNotEmpty) 'p_note': note.trim(),
        },
      );
      return _parseOperationResult(Map<String, dynamic>.from(res as Map));
    } on SavingsFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Future<GoalOperationResult> updateGoalStatus({
    required String goalId,
    required String action,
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
        'complete_or_cancel_goal',
        params: {
          'p_goal_id': goalId,
          'p_action': action,
        },
      );
      return _parseOperationResult(Map<String, dynamic>.from(res as Map));
    } on SavingsFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SavingsFailure(SavingsFailureCode.network, details: error.message);
    }
  }

  @override
  Stream<void> watchGoalChanges() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const Stream.empty();

    late final StreamController<void> controller;
    late final RealtimeChannel channel;

    controller = StreamController<void>(
      onListen: () {
        channel = _client
            .channel('public:savings_goals:$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'savings_goals',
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
              table: 'goal_entries',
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

  GoalOperationResult _parseOperationResult(Map<String, dynamic> map) {
    final goalMap = Map<String, dynamic>.from(map['goal'] as Map);
    final goal = SavingsGoal.fromMap(goalMap);
    GoalEntry? entry;
    if (map['entry'] is Map) {
      entry = GoalEntry.fromMap(
        Map<String, dynamic>.from(map['entry'] as Map),
        goal.currency,
      );
    }
    final released = map['released_minor'];
    return GoalOperationResult(
      goal: goal,
      entry: entry,
      completedNow: map['completed_now'] == true,
      releasedMinor: released is num ? BigInt.from(released.toInt()) : null,
    );
  }

  String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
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
    if (msg.contains('GOAL_NOT_FOUND')) {
      return const SavingsFailure(SavingsFailureCode.goalNotFound);
    }
    if (msg.contains('GOAL_NOT_ACTIVE')) {
      return const SavingsFailure(SavingsFailureCode.goalNotActive);
    }
    if (msg.contains('EXCEEDS_ACCOUNT_BALANCE')) {
      return const SavingsFailure(SavingsFailureCode.exceedsAccountBalance);
    }
    if (msg.contains('INSUFFICIENT_GOAL_BALANCE')) {
      return const SavingsFailure(SavingsFailureCode.insufficientGoalBalance);
    }
    if (msg.contains('INVALID_GOAL_ACTION')) {
      return const SavingsFailure(SavingsFailureCode.invalidGoalAction);
    }
    if (msg.contains('INVALID_GOAL_NAME')) {
      return const SavingsFailure(SavingsFailureCode.invalidGoalName);
    }
    if (msg.contains('INVALID_DEADLINE')) {
      return const SavingsFailure(SavingsFailureCode.invalidDeadline);
    }
    if (msg.contains('NOT_A_SAVINGS_ACCOUNT')) {
      return const SavingsFailure(SavingsFailureCode.notASavingsAccount);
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

