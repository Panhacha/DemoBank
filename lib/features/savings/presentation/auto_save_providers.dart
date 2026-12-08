import 'dart:async';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/savings/data/supabase_auto_save_repository.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_repository.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final autoSaveRepositoryProvider = Provider<AutoSaveRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseAutoSaveRepository(Supabase.instance.client);
  }
  return const EmptyAutoSaveRepository();
});

class AutoSaveRulesNotifier extends AsyncNotifier<List<AutoSaveRule>> {
  StreamSubscription<void>? _sub;

  @override
  Future<List<AutoSaveRule>> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    if (authStatus != AuthFlowStatus.authenticated) return const [];

    final repo = ref.watch(autoSaveRepositoryProvider);
    _sub?.cancel();
    _sub = repo.watchAutoSaveChanges().listen((_) {
      _silentRefresh();
    });
    ref.onDispose(() => _sub?.cancel());

    return repo.fetchRules();
  }

  Future<void> _silentRefresh() async {
    try {
      final list = await ref.read(autoSaveRepositoryProvider).fetchRules();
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
      () => ref.read(autoSaveRepositoryProvider).fetchRules(),
    );
  }
}

final autoSaveRulesProvider =
    AsyncNotifierProvider<AutoSaveRulesNotifier, List<AutoSaveRule>>(
  AutoSaveRulesNotifier.new,
);

final autoSaveRunsProvider =
    FutureProvider.family<List<AutoSaveRun>, String?>((ref, ruleId) {
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );
  if (authStatus != AuthFlowStatus.authenticated) return const [];
  return ref.watch(autoSaveRepositoryProvider).fetchRuns(ruleId: ruleId);
});

