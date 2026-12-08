import 'dart:async';
import 'dart:io';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/spending/domain/budget_models.dart';
import 'package:demo_bank_app/features/spending/domain/budget_repository.dart';
import 'package:demo_bank_app/features/spending/domain/spending_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseBudgetRepository implements BudgetRepository {
  SupabaseBudgetRepository(this._client);

  final SupabaseClient _client;

  String _isoMonthStart(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$y-$m-01';
  }

  @override
  Future<List<BudgetStatusItem>> fetchBudgetOverview({
    required DateTime month,
    required CurrencyCode currency,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];

    try {
      final res = await _client.rpc(
        'get_budget_overview',
        params: {
          'p_month': _isoMonthStart(month),
          'p_currency': currency.code,
        },
      );
      if (res is! List) return const [];
      return res
          .map(
            (e) => BudgetStatusItem.fromMap(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  @override
  Future<List<BudgetHistoryEntry>> fetchBudgetHistory({
    required CurrencyCode currency,
    int months = 6,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];

    try {
      final res = await _client.rpc(
        'get_budget_history',
        params: {
          'p_currency': currency.code,
          'p_months': months,
        },
      );
      if (res is! List) return const [];
      return res
          .map(
            (e) => BudgetHistoryEntry.fromMap(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  @override
  Future<void> upsertBudget({
    required DateTime month,
    required CurrencyCode currency,
    required Money limit,
    String? categoryId,
    int alertPercent = 80,
    bool rollover = false,
  }) async {
    try {
      await _client.rpc(
        'upsert_budget',
        params: {
          'p_month': _isoMonthStart(month),
          'p_currency': currency.code,
          'p_limit_minor': limit.minorUnits.toInt(),
          'p_category_id': categoryId,
          'p_alert_percent': alertPercent,
          'p_rollover': rollover,
        },
      );
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  @override
  Future<void> deleteBudget(String budgetId) async {
    try {
      await _client.rpc(
        'delete_budget',
        params: {'p_budget_id': budgetId},
      );
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  @override
  Future<int> copyLastMonthBudgets({
    required DateTime targetMonth,
    required CurrencyCode currency,
  }) async {
    try {
      final res = await _client.rpc(
        'copy_last_month_budgets',
        params: {
          'p_target_month': _isoMonthStart(targetMonth),
          'p_currency': currency.code,
        },
      );
      if (res is Map) {
        return (res['copied_count'] as num?)?.toInt() ?? 0;
      }
      return 0;
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  @override
  Stream<void> watchBudgetChanges() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const Stream.empty();

    late final StreamController<void> controller;
    late final RealtimeChannel channel;

    controller = StreamController<void>(
      onListen: () {
        channel = _client
            .channel('public:budgets:$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'budgets',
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
              table: 'budget_alerts',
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

  SpendingFailure _mapPostgrest(PostgrestException error) {
    final msg = error.message.toUpperCase();
    if (msg.contains('UNAUTHORIZED')) {
      return const SpendingFailure(SpendingFailureCode.unauthorized);
    }
    if (msg.contains('CATEGORY_NOT_FOUND')) {
      return const SpendingFailure(SpendingFailureCode.categoryNotFound);
    }
    return SpendingFailure(SpendingFailureCode.unknown, details: error.message);
  }
}

