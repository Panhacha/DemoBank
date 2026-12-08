import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/notifications/data/supabase_alert_rule_repository.dart';
import 'package:demo_bank_app/features/notifications/domain/alert_rule.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final alertRuleRepositoryProvider = Provider<AlertRuleRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseAlertRuleRepository(Supabase.instance.client);
  }
  return const EmptyAlertRuleRepository();
});

final alertRulesProvider =
    AsyncNotifierProvider<AlertRulesNotifier, List<AlertRule>>(
  AlertRulesNotifier.new,
  retry: (retryCount, error) => null,
);

class AlertRulesNotifier extends AsyncNotifier<List<AlertRule>> {
  @override
  Future<List<AlertRule>> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    if (authStatus != AuthFlowStatus.authenticated) return const [];
    return ref.watch(alertRuleRepositoryProvider).fetchRules();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(alertRuleRepositoryProvider).fetchRules(),
    );
  }

  Future<AlertRule> saveRule({
    required AlertRuleType type,
    String? accountId,
    required BigInt thresholdMinor,
    required CurrencyCode currency,
    required bool isActive,
    int? daysBefore,
  }) async {
    final saved = await ref.read(alertRuleRepositoryProvider).upsertRule(
          type: type,
          accountId: accountId,
          thresholdMinor: thresholdMinor,
          currency: currency,
          isActive: isActive,
          daysBefore: daysBefore,
        );

    final current = state.asData?.value ?? const <AlertRule>[];
    final idx = current.indexWhere((r) => r.id == saved.id);
    if (idx >= 0) {
      final updated = [...current]..[idx] = saved;
      state = AsyncData(updated);
    } else {
      state = AsyncData([...current, saved]);
    }
    return saved;
  }

  Future<void> deleteRule(String ruleId) async {
    await ref.read(alertRuleRepositoryProvider).deleteRule(ruleId);
    final current = state.asData?.value ?? const <AlertRule>[];
    state = AsyncData(current.where((r) => r.id != ruleId).toList());
  }
}

