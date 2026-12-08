import 'dart:io';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/notifications/domain/alert_rule.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAlertRuleRepository implements AlertRuleRepository {
  SupabaseAlertRuleRepository(this._client);

  final SupabaseClient _client;

  NotificationFailure _mapError(Object error) {
    if (error is NotificationFailure) return error;
    if (error is SocketException) {
      return const NotificationFailure(NotificationFailureCode.network);
    }
    if (error is PostgrestException) {
      final msg = error.message.toUpperCase();
      if (msg.contains('UNAUTHENTICATED')) {
        return const NotificationFailure(
          NotificationFailureCode.unauthenticated,
        );
      }
    }
    final raw = error.toString().toLowerCase();
    if (raw.contains('socket') ||
        raw.contains('network') ||
        raw.contains('failed host lookup')) {
      return const NotificationFailure(NotificationFailureCode.network);
    }
    return const NotificationFailure(NotificationFailureCode.unknown);
  }

  @override
  Future<List<AlertRule>> fetchRules() async {
    try {
      final raw = await _client.rpc<dynamic>('get_alert_rules');
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => AlertRule.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<AlertRule> upsertRule({
    required AlertRuleType type,
    String? accountId,
    required BigInt thresholdMinor,
    required CurrencyCode currency,
    required bool isActive,
    int? daysBefore,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'upsert_alert_rule',
        params: {
          'p_type': type.value,
          'p_account_id': accountId,
          'p_threshold_minor': thresholdMinor.toInt(),
          'p_currency': currency.code,
          'p_is_active': isActive,
          'p_days_before': daysBefore,
        },
      );
      if (raw is Map) {
        return AlertRule.fromJson(Map<String, dynamic>.from(raw));
      }
      throw const NotificationFailure(NotificationFailureCode.unknown);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<bool> deleteRule(String ruleId) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'delete_alert_rule',
        params: {'p_rule_id': ruleId},
      );
      return raw == true;
    } catch (e) {
      throw _mapError(e);
    }
  }
}

class EmptyAlertRuleRepository implements AlertRuleRepository {
  const EmptyAlertRuleRepository();

  @override
  Future<List<AlertRule>> fetchRules() async => const [];

  @override
  Future<AlertRule> upsertRule({
    required AlertRuleType type,
    String? accountId,
    required BigInt thresholdMinor,
    required CurrencyCode currency,
    required bool isActive,
    int? daysBefore,
  }) async {
    return AlertRule(
      id: 'local-${type.value}-${accountId ?? currency.code}',
      type: type,
      accountId: accountId,
      thresholdMinor: thresholdMinor,
      currency: currency,
      daysBefore: daysBefore,
      isActive: isActive,
      hysteresisMinor:
          LowBalanceEvaluator.defaultHysteresisMinor(thresholdMinor, currency),
      isTriggered: false,
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<bool> deleteRule(String ruleId) async => true;
}

