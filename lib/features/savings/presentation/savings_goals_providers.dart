import 'dart:async';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/savings/data/supabase_savings_goals_repository.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goal.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goals_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final savingsGoalsRepositoryProvider = Provider<SavingsGoalsRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseSavingsGoalsRepository(Supabase.instance.client);
  }
  return const EmptySavingsGoalsRepository();
});

class SavingsGoalsNotifier extends AsyncNotifier<List<SavingsGoal>> {
  StreamSubscription<void>? _sub;

  @override
  Future<List<SavingsGoal>> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    if (authStatus != AuthFlowStatus.authenticated) return const [];

    final repo = ref.watch(savingsGoalsRepositoryProvider);
    _sub?.cancel();
    _sub = repo.watchGoalChanges().listen((_) {
      _silentRefresh();
    });
    ref.onDispose(() => _sub?.cancel());

    return repo.fetchGoals();
  }

  Future<void> _silentRefresh() async {
    try {
      final list = await ref.read(savingsGoalsRepositoryProvider).fetchGoals();
      state = AsyncData(list);
    } catch (_) {
      // Preserve last known state on transient realtime failure
    }
  }

  Future<void> refresh({bool showLoading = false}) async {
    if (showLoading) {
      state = const AsyncLoading();
    }
    state = await AsyncValue.guard(
      () => ref.read(savingsGoalsRepositoryProvider).fetchGoals(),
    );
  }
}

final savingsGoalsProvider =
    AsyncNotifierProvider<SavingsGoalsNotifier, List<SavingsGoal>>(
  SavingsGoalsNotifier.new,
);

/// Map of `accountId -> total earmarked minor units` across all non-cancelled goals.
final earmarkedByAccountProvider = Provider<Map<String, BigInt>>((ref) {
  final goals = ref.watch(savingsGoalsProvider).asData?.value ?? const [];
  final map = <String, BigInt>{};
  for (final goal in goals) {
    if (goal.isCancelled) continue;
    map[goal.accountId] =
        (map[goal.accountId] ?? BigInt.zero) + goal.saved.minorUnits;
  }
  return map;
});

final savingsGoalDetailProvider =
    FutureProvider.family<SavingsGoal?, String>((ref, goalId) {
  return ref.watch(savingsGoalsRepositoryProvider).fetchGoalDetail(goalId);
});

typedef GoalEntriesKey = ({String goalId, CurrencyCode currency});

final goalEntriesProvider =
    FutureProvider.family<List<GoalEntry>, GoalEntriesKey>((ref, key) {
  return ref
      .watch(savingsGoalsRepositoryProvider)
      .fetchGoalEntries(key.goalId, currency: key.currency);
});

