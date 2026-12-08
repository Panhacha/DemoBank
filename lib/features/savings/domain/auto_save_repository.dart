import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';

/// Abstract repository for Module 4 Phase 3 (Auto Save rules & run history).
abstract class AutoSaveRepository {
  Future<List<AutoSaveRule>> fetchRules();

  Future<List<AutoSaveRun>> fetchRuns({String? ruleId});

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
  });

  Future<AutoSaveRule> setRuleStatus({
    required String ruleId,
    required AutoSaveStatus status,
  });

  /// Manually executes a user's active fixed / % of income rule for testing.
  Future<AutoSaveRunResult> runRuleNow({
    required String ruleId,
    required CurrencyCode currency,
    required String idempotencyKey,
  });

  Stream<void> watchAutoSaveChanges();
}

class EmptyAutoSaveRepository implements AutoSaveRepository {
  const EmptyAutoSaveRepository();

  @override
  Future<List<AutoSaveRule>> fetchRules() async => const [];

  @override
  Future<List<AutoSaveRun>> fetchRuns({String? ruleId}) async => const [];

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
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Future<AutoSaveRule> setRuleStatus({
    required String ruleId,
    required AutoSaveStatus status,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Future<AutoSaveRunResult> runRuleNow({
    required String ruleId,
    required CurrencyCode currency,
    required String idempotencyKey,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Stream<void> watchAutoSaveChanges() => const Stream.empty();
}

