import 'dart:io';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/spending/domain/spending_category.dart';
import 'package:demo_bank_app/features/spending/domain/spending_failure.dart';
import 'package:demo_bank_app/features/spending/domain/spending_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseSpendingRepository implements SpendingRepository {
  SupabaseSpendingRepository(this._client);

  final SupabaseClient _client;

  String _isoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Future<List<SpendingCategory>> fetchCategories({
    bool includeHidden = false,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];

    try {
      final results = await Future.wait([
        _client
            .from('categories')
            .select(
              'id, code, user_id, name_km, name_en, icon, color, kind, is_default, is_hidden',
            )
            .order('is_default', ascending: false)
            .order('name_en', ascending: true),
        _client
            .from('user_hidden_categories')
            .select('category_id')
            .eq('user_id', userId),
      ]);

      final catRows = results[0] as List<dynamic>;
      final hiddenRows = results[1] as List<dynamic>;
      final hiddenIds = hiddenRows
          .map((r) => (r as Map)['category_id']?.toString() ?? '')
          .toSet();

      final list = catRows.map((row) {
        final map = Map<String, dynamic>.from(row as Map);
        final id = (map['id'] ?? '').toString();
        return SpendingCategory.fromMap(
          map,
          hiddenByUserOverride: hiddenIds.contains(id),
        );
      }).toList();

      if (includeHidden) return list;
      return list.where((c) => !c.isHidden).toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  @override
  Future<SpendingCategory> upsertCustomCategory({
    String? categoryId,
    required String nameKm,
    required String nameEn,
    required String icon,
    required String colorHex,
    required CategoryKind kind,
  }) async {
    try {
      final res = await _client.rpc(
        'upsert_custom_category',
        params: {
          'p_category_id': categoryId,
          'p_name_km': nameKm.trim(),
          'p_name_en': nameEn.trim(),
          'p_icon': icon,
          'p_color': colorHex,
          'p_kind': kind.wire,
        },
      );
      return SpendingCategory.fromMap(Map<String, dynamic>.from(res as Map));
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  @override
  Future<void> setCategoryHidden({
    required String categoryId,
    required bool isHidden,
  }) async {
    try {
      await _client.rpc(
        'set_category_hidden',
        params: {
          'p_category_id': categoryId,
          'p_hidden': isHidden,
        },
      );
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  @override
  Future<MonthlyCashflowSummary> fetchMonthlySummary({
    required DateTime anchorDate,
    required CurrencyCode currency,
    required TrackingPeriod period,
  }) async {
    try {
      final res = await _client.rpc(
        'get_monthly_summary',
        params: {
          'p_month': _isoDate(anchorDate),
          'p_currency': currency.code,
          'p_period': period.wire,
        },
      );
      return MonthlyCashflowSummary.fromMap(
        Map<String, dynamic>.from(res as Map),
        period,
      );
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  @override
  Future<List<CategoryBreakdownItem>> fetchCategoryBreakdown({
    required DateTime anchorDate,
    required CurrencyCode currency,
    required CategoryKind kind,
    required TrackingPeriod period,
  }) async {
    try {
      final res = await _client.rpc(
        'get_category_breakdown',
        params: {
          'p_month': _isoDate(anchorDate),
          'p_currency': currency.code,
          'p_kind': kind.wire,
          'p_period': period.wire,
        },
      );
      if (res is! List) return const [];
      return res
          .map(
            (e) => CategoryBreakdownItem.fromMap(
              Map<String, dynamic>.from(e as Map),
              currency,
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
  Future<List<CategorizedTransaction>> fetchCategorizedTransactions({
    DateTime? anchorDate,
    TrackingPeriod period = TrackingPeriod.monthly,
    CurrencyCode? currency,
    String? categoryId,
    String? search,
    bool includeInternal = true,
    int limit = 100,
  }) async {
    try {
      final res = await _client.rpc(
        'get_categorized_transactions',
        params: {
          'p_month': anchorDate != null ? _isoDate(anchorDate) : null,
          'p_period': period.wire,
          'p_currency': currency?.code,
          'p_category_id': categoryId,
          'p_search': search != null && search.trim().isNotEmpty
              ? search.trim()
              : null,
          'p_include_internal': includeInternal,
          'p_limit': limit,
        },
      );
      if (res is! List) return const [];
      return res
          .map(
            (e) => CategorizedTransaction.fromMap(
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
  Future<SetCategoryResult> setTransactionCategory({
    required String transactionId,
    required String categoryId,
    required bool applyToSimilar,
  }) async {
    try {
      final res = await _client.rpc(
        'set_transaction_category',
        params: {
          'p_transaction_id': transactionId,
          'p_category_id': categoryId,
          'p_apply_to_similar': applyToSimilar,
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      return SetCategoryResult(
        transactionId: (map['transaction_id'] ?? transactionId).toString(),
        categoryId: (map['category_id'] ?? categoryId).toString(),
        ruleCreated: map['rule_created'] == true,
        similarUpdated: (map['similar_updated'] as num?)?.toInt() ?? 0,
      );
    } on PostgrestException catch (error) {
      throw _mapPostgrest(error);
    } on SocketException catch (error) {
      throw SpendingFailure(SpendingFailureCode.network, details: error.message);
    }
  }

  SpendingFailure _mapPostgrest(PostgrestException error) {
    final msg = error.message.toUpperCase();
    if (msg.contains('UNAUTHORIZED')) {
      return const SpendingFailure(SpendingFailureCode.unauthorized);
    }
    if (msg.contains('CATEGORY_NOT_FOUND')) {
      return const SpendingFailure(SpendingFailureCode.categoryNotFound);
    }
    if (msg.contains('TRANSACTION_NOT_FOUND')) {
      return const SpendingFailure(SpendingFailureCode.transactionNotFound);
    }
    if (msg.contains('INVALID_CATEGORY_NAME')) {
      return const SpendingFailure(SpendingFailureCode.invalidCategoryName);
    }
    return SpendingFailure(SpendingFailureCode.unknown, details: error.message);
  }
}

