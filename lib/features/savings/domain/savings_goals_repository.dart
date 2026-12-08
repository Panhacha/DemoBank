import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goal.dart';

/// Abstract repository for Module 4 Phase 2 (Savings Goals).
/// Every balance or goal earmark mutation executes server-side via atomic RPCs.
abstract class SavingsGoalsRepository {
  Future<List<SavingsGoal>> fetchGoals({String? accountId});

  Future<SavingsGoal?> fetchGoalDetail(String goalId);

  Future<List<GoalEntry>> fetchGoalEntries(
    String goalId, {
    required CurrencyCode currency,
  });

  Future<SavingsGoal> createGoal({
    required String accountId,
    required String name,
    required Money target,
    DateTime? deadline,
    required String icon,
    required String colorHex,
  });

  Future<GoalOperationResult> depositToGoal({
    required String goalId,
    required String fromAccountId,
    required Money amount,
    required String idempotencyKey,
    String? note,
  });

  /// Withdraws from a goal.
  /// If [toAccountId] differs from the goal's linked savings account, [pin] MUST
  /// be provided and verified server-side before moving funds.
  Future<GoalOperationResult> withdrawFromGoal({
    required String goalId,
    required String toAccountId,
    required Money amount,
    required String idempotencyKey,
    String? pin,
    String? note,
  });

  /// Actions: `'complete'`, `'pause'`, `'resume'`, `'cancel'`.
  /// Cancelling a goal with a positive saved balance requires [pin].
  Future<GoalOperationResult> updateGoalStatus({
    required String goalId,
    required String action,
    String? pin,
  });

  Stream<void> watchGoalChanges();
}

class EmptySavingsGoalsRepository implements SavingsGoalsRepository {
  const EmptySavingsGoalsRepository();

  @override
  Future<List<SavingsGoal>> fetchGoals({String? accountId}) async => const [];

  @override
  Future<SavingsGoal?> fetchGoalDetail(String goalId) async => null;

  @override
  Future<List<GoalEntry>> fetchGoalEntries(
    String goalId, {
    required CurrencyCode currency,
  }) async => const [];

  @override
  Future<SavingsGoal> createGoal({
    required String accountId,
    required String name,
    required Money target,
    DateTime? deadline,
    required String icon,
    required String colorHex,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Future<GoalOperationResult> depositToGoal({
    required String goalId,
    required String fromAccountId,
    required Money amount,
    required String idempotencyKey,
    String? note,
  }) async {
    throw UnsupportedError('Supabase is not configured');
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
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Future<GoalOperationResult> updateGoalStatus({
    required String goalId,
    required String action,
    String? pin,
  }) async {
    throw UnsupportedError('Supabase is not configured');
  }

  @override
  Stream<void> watchGoalChanges() => const Stream.empty();
}

