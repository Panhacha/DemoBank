import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/data/biometric_service.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/domain/transaction_repository.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:demo_bank_app/features/savings/domain/goal_projection_calculator.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goal.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goals_repository.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goal_detail_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_screen.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestAuthController extends AuthController {
  @override
  Future<AuthStateSnapshot> build() async => AuthStateSnapshot(
        status: AuthFlowStatus.authenticated,
        profile: UserProfile(
          id: 'u1',
          fullName: 'Sok Panha',
          hasPin: true,
          createdAt: DateTime(2026),
        ),
      );
}

class _TestSecureStorage extends SecureStorageService {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
  @override
  Future<bool> isBiometricEnabled() async => false;
  @override
  Future<void> setBiometricEnabled(bool enabled) async {}
}

class _TestBiometricService extends BiometricService {
  @override
  Future<bool> isBiometricAvailable() async => false;
  @override
  Future<bool> authenticate({required String localizedReason}) async => false;
}

class _FakeAccountRepo implements AccountRepository {
  _FakeAccountRepo(this.accounts);
  final List<BankAccount> accounts;

  @override
  Future<List<BankAccount>> fetchAccounts() async => accounts;
  @override
  Stream<void> watchAccountChanges(String userId) => const Stream.empty();
  @override
  Future<BankAccount> openAccount({
    required AccountType type,
    required CurrencyCode currency,
    String? nickname,
  }) async => accounts.first;
  @override
  Future<void> updateNickname({required String accountId, required String nickname}) async {}
  @override
  Future<void> setPrimaryAccount({required String accountId}) async {}
  @override
  Future<void> freezeAccount({required String accountId, required String pin}) async {}
  @override
  Future<void> unfreezeAccount({required String accountId, required String pin}) async {}
  @override
  Future<void> closeAccount({required String accountId, required String pin}) async {}
}

class _FakeTxRepo implements TransactionRepository {
  @override
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  }) async => const [];
  @override
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  }) async => const [];
  @override
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async => throw UnimplementedError();
  @override
  Future<BankTransaction> mockTransfer({
    required String fromAccountId,
    required String toAccount,
    required Money amount,
    String? counterpartyName,
    String? reference,
    String? note,
  }) async => throw UnimplementedError();
  @override
  Stream<void> watchTransactionChanges() => const Stream.empty();
}

class _FakeGoalsRepo implements SavingsGoalsRepository {
  _FakeGoalsRepo(this.goals);

  List<SavingsGoal> goals;
  List<GoalEntry> entries = const [];

  String? lastDepositIdempotencyKey;
  String? lastWithdrawIdempotencyKey;
  String? lastWithdrawPin;
  int depositCalls = 0;
  int withdrawCalls = 0;

  @override
  Future<List<SavingsGoal>> fetchGoals({String? accountId}) async {
    if (accountId == null) return goals;
    return goals.where((g) => g.accountId == accountId).toList();
  }

  @override
  Future<SavingsGoal?> fetchGoalDetail(String goalId) async =>
      goals.where((g) => g.id == goalId).firstOrNull;

  @override
  Future<List<GoalEntry>> fetchGoalEntries(
    String goalId, {
    required CurrencyCode currency,
  }) async =>
      entries.where((e) => e.goalId == goalId).toList();

  @override
  Future<SavingsGoal> createGoal({
    required String accountId,
    required String name,
    required Money target,
    DateTime? deadline,
    required String icon,
    required String colorHex,
  }) async {
    final created = SavingsGoal(
      id: 'goal-created',
      userId: 'u1',
      accountId: accountId,
      name: name,
      icon: icon,
      colorHex: colorHex,
      target: target,
      saved: Money.fromMinorUnits(BigInt.zero, target.currency),
      currency: target.currency,
      status: SavingsGoalStatus.active,
      createdAt: DateTime(2026, 1, 1),
      deadline: deadline,
    );
    goals = [created, ...goals];
    return created;
  }

  @override
  Future<GoalOperationResult> depositToGoal({
    required String goalId,
    required String fromAccountId,
    required Money amount,
    required String idempotencyKey,
    String? note,
  }) async {
    depositCalls++;
    lastDepositIdempotencyKey = idempotencyKey;
    final idx = goals.indexWhere((g) => g.id == goalId);
    final old = goals[idx];
    final newSaved = old.saved + amount;
    final completedNow = newSaved.minorUnits >= old.target.minorUnits;
    final updated = SavingsGoal(
      id: old.id,
      userId: old.userId,
      accountId: old.accountId,
      name: old.name,
      icon: old.icon,
      colorHex: old.colorHex,
      target: old.target,
      saved: newSaved,
      currency: old.currency,
      status: completedNow ? SavingsGoalStatus.completed : old.status,
      createdAt: old.createdAt,
      deadline: old.deadline,
      completedAt: completedNow ? DateTime.now() : old.completedAt,
    );
    goals = [...goals]..[idx] = updated;
    final entry = GoalEntry(
      id: 'entry-$depositCalls',
      goalId: goalId,
      type: GoalEntryType.deposit,
      amount: amount,
      balanceAfter: newSaved,
      createdAt: DateTime.now(),
      sourceAccountId: fromAccountId,
      note: note,
      idempotencyKey: idempotencyKey,
    );
    entries = [entry, ...entries];
    return GoalOperationResult(
      goal: updated,
      entry: entry,
      completedNow: completedNow,
    );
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
    withdrawCalls++;
    lastWithdrawIdempotencyKey = idempotencyKey;
    lastWithdrawPin = pin;
    final idx = goals.indexWhere((g) => g.id == goalId);
    final old = goals[idx];
    final newSaved = old.saved - amount;
    final updated = SavingsGoal(
      id: old.id,
      userId: old.userId,
      accountId: old.accountId,
      name: old.name,
      icon: old.icon,
      colorHex: old.colorHex,
      target: old.target,
      saved: newSaved,
      currency: old.currency,
      status: SavingsGoalStatus.active,
      createdAt: old.createdAt,
      deadline: old.deadline,
    );
    goals = [...goals]..[idx] = updated;
    return GoalOperationResult(goal: updated);
  }

  @override
  Future<GoalOperationResult> updateGoalStatus({
    required String goalId,
    required String action,
    String? pin,
  }) async {
    final idx = goals.indexWhere((g) => g.id == goalId);
    final old = goals[idx];
    return GoalOperationResult(goal: old);
  }

  @override
  Stream<void> watchGoalChanges() => const Stream.empty();
}

void main() {
  group('GoalProjectionCalculator (pure integer/date math)', () {
    test('detects On Track pace, projected date, and required monthly saving', () {
      // Created 30 days ago, 90 days total span (60 days left).
      // Saved $400 of $1,000 (40% saved vs 33.3% time elapsed => On Track).
      final now = DateTime(2026, 4, 1);
      final goal = SavingsGoal(
        id: 'g1',
        userId: 'u1',
        accountId: 'sav-1',
        name: 'Emergency Fund',
        icon: 'emergency',
        colorHex: '#10B981',
        target: Money.parse('1000.00', CurrencyCode.usd),
        saved: Money.parse('400.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        status: SavingsGoalStatus.active,
        createdAt: DateTime(2026, 3, 2), // 30 days elapsed
        deadline: DateTime(2026, 5, 31), // 60 days left
      );

      final proj = GoalProjectionCalculator.compute(goal, now: now);

      expect(proj.progressPercent, 40);
      expect(proj.daysLeft, 60);
      expect(proj.paceStatus, GoalPaceStatus.onTrack);
      // Remaining = $600 over 60 days => $300.00 / month
      expect(proj.requiredMonthlySaving, Money.parse('300.00', CurrencyCode.usd));
      // Daily pace = $400 / 30d => remaining $600 takes 45 days => May 16, 2026
      expect(proj.projectedCompletionDate, DateTime(2026, 5, 16));
    });

    test('detects Behind pace when saved lags elapsed timeline', () {
      final now = DateTime(2026, 5, 1);
      final goal = SavingsGoal(
        id: 'g2',
        userId: 'u1',
        accountId: 'sav-1',
        name: 'Laptop',
        icon: 'laptop',
        colorHex: '#3B82F6',
        target: Money.parse('1000.00', CurrencyCode.usd),
        saved: Money.parse('200.00', CurrencyCode.usd), // 20% saved at 50% time
        currency: CurrencyCode.usd,
        status: SavingsGoalStatus.active,
        createdAt: DateTime(2026, 3, 2), // 60 days elapsed
        deadline: DateTime(2026, 6, 30), // 60 days left (120 total)
      );

      final proj = GoalProjectionCalculator.compute(goal, now: now);

      expect(proj.progressPercent, 20);
      expect(proj.paceStatus, GoalPaceStatus.behind);
      expect(proj.requiredMonthlySaving, Money.parse('400.00', CurrencyCode.usd));
    });

    test('handles Overdue, Completed, and No-Deadline goals cleanly', () {
      final now = DateTime(2026, 6, 10);

      final overdue = SavingsGoal(
        id: 'g3',
        userId: 'u1',
        accountId: 'sav-1',
        name: 'Overdue Trip',
        icon: 'flight',
        colorHex: '#F59E0B',
        target: Money.parse('500.00', CurrencyCode.usd),
        saved: Money.parse('250.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        status: SavingsGoalStatus.active,
        createdAt: DateTime(2026, 1, 1),
        deadline: DateTime(2026, 6, 1),
      );
      final overdueProj = GoalProjectionCalculator.compute(overdue, now: now);
      expect(overdueProj.paceStatus, GoalPaceStatus.overdue);
      expect(overdueProj.daysLeft, -9);

      final flexible = SavingsGoal(
        id: 'g4',
        userId: 'u1',
        accountId: 'sav-1',
        name: 'Flexible KHR',
        icon: 'savings',
        colorHex: '#10B981',
        target: Money.parse('4000000', CurrencyCode.khr),
        saved: Money.parse('1000000', CurrencyCode.khr),
        currency: CurrencyCode.khr,
        status: SavingsGoalStatus.active,
        createdAt: DateTime(2026, 6, 1),
      );
      final flexProj = GoalProjectionCalculator.compute(flexible, now: now);
      expect(flexProj.paceStatus, GoalPaceStatus.noDeadline);
      expect(flexProj.progressPercent, 25);
      expect(flexProj.requiredMonthlySaving, isNull);
    });
  });

  group('Savings Goals Phase 2 UI flows', () {
    testWidgets('SavingsGoalsScreen renders goal progress, days left, and On Track badge',
        (tester) async {
      final now = DateTime.now();
      final goal = SavingsGoal(
        id: 'g-ui-1',
        userId: 'u1',
        accountId: 'sav-1',
        name: 'Japan Holiday',
        icon: 'flight',
        colorHex: '#10B981',
        target: Money.parse('1000.00', CurrencyCode.usd),
        saved: Money.parse('600.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        status: SavingsGoalStatus.active,
        createdAt: now.subtract(const Duration(days: 20)),
        deadline: now.add(const Duration(days: 40)),
      );

      final repo = _FakeGoalsRepo([goal]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            savingsGoalsRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SavingsGoalsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Japan Holiday'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      expect(find.text('On Track'), findsOneWidget);
      expect(find.textContaining('600.00 USD / 1,000.00 USD'), findsOneWidget);
    });

    testWidgets(
        'SavingsGoalDetailScreen deposits with UUID idempotency key and triggers celebration on 100%',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final savingsAcc = BankAccount(
        id: 'sav-1',
        userId: 'u1',
        accountNo: '222333444',
        nickname: 'Flexi Savings',
        type: AccountType.savings,
        currency: CurrencyCode.usd,
        balance: Money.parse('500.00', CurrencyCode.usd),
        availableBalance: Money.parse('500.00', CurrencyCode.usd),
        createdAt: DateTime(2026),
      );
      final checkingAcc = BankAccount(
        id: 'chk-1',
        userId: 'u1',
        accountNo: '111222333',
        nickname: 'Main USD',
        type: AccountType.current,
        currency: CurrencyCode.usd,
        balance: Money.parse('900.00', CurrencyCode.usd),
        availableBalance: Money.parse('900.00', CurrencyCode.usd),
        createdAt: DateTime(2026),
      );

      final goal = SavingsGoal(
        id: 'g-complete',
        userId: 'u1',
        accountId: 'sav-1',
        name: 'New Phone',
        icon: 'phone',
        colorHex: '#10B981',
        target: Money.parse('200.00', CurrencyCode.usd),
        saved: Money.parse('150.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        status: SavingsGoalStatus.active,
        createdAt: DateTime(2026, 1, 1),
      );

      final goalsRepo = _FakeGoalsRepo([goal]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            accountRepositoryProvider
                .overrideWithValue(_FakeAccountRepo([savingsAcc, checkingAcc])),
            transactionRepositoryProvider.overrideWithValue(_FakeTxRepo()),
            savingsGoalsRepositoryProvider.overrideWithValue(goalsRepo),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
            biometricServiceProvider.overrideWithValue(_TestBiometricService()),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SavingsGoalDetailScreen(goalId: 'g-complete'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Deposit sheet
      await tester.tap(find.text('Deposit'));
      await tester.pumpAndSettle();

      // Tap "Fill remaining" chip ($50.00)
      await tester.tap(find.textContaining('Fill remaining'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm Deposit'));
      await tester.pumpAndSettle();

      expect(goalsRepo.depositCalls, 1);
      expect(goalsRepo.lastDepositIdempotencyKey, isNotNull);
      expect(goalsRepo.lastDepositIdempotencyKey!.length, 36);
      expect(find.text('Goal Completed!'), findsOneWidget);
    });

    testWidgets('Withdraw to current account requires PIN confirmation',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final savingsAcc = BankAccount(
        id: 'sav-1',
        userId: 'u1',
        accountNo: '222333444',
        nickname: 'Flexi Savings',
        type: AccountType.savings,
        currency: CurrencyCode.usd,
        balance: Money.parse('500.00', CurrencyCode.usd),
        availableBalance: Money.parse('500.00', CurrencyCode.usd),
        createdAt: DateTime(2026),
      );
      final checkingAcc = BankAccount(
        id: 'chk-1',
        userId: 'u1',
        accountNo: '111222333',
        nickname: 'Main USD',
        type: AccountType.current,
        currency: CurrencyCode.usd,
        balance: Money.parse('900.00', CurrencyCode.usd),
        availableBalance: Money.parse('900.00', CurrencyCode.usd),
        createdAt: DateTime(2026),
      );

      final goal = SavingsGoal(
        id: 'g-wd',
        userId: 'u1',
        accountId: 'sav-1',
        name: 'Travel Pot',
        icon: 'flight',
        colorHex: '#3B82F6',
        target: Money.parse('500.00', CurrencyCode.usd),
        saved: Money.parse('200.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        status: SavingsGoalStatus.active,
        createdAt: DateTime(2026, 1, 1),
      );

      final goalsRepo = _FakeGoalsRepo([goal]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            accountRepositoryProvider
                .overrideWithValue(_FakeAccountRepo([savingsAcc, checkingAcc])),
            transactionRepositoryProvider.overrideWithValue(_FakeTxRepo()),
            savingsGoalsRepositoryProvider.overrideWithValue(goalsRepo),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
            biometricServiceProvider.overrideWithValue(_TestBiometricService()),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SavingsGoalDetailScreen(goalId: 'g-wd'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Withdraw'));
      await tester.pumpAndSettle();

      // Default destination is checkingAcc ('Main USD'), so PIN is required
      await tester.tap(find.textContaining('Withdraw all'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm with PIN & Withdraw'));
      await tester.pumpAndSettle();

      // Enter 6-digit PIN 123456
      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(goalsRepo.withdrawCalls, 1);
      expect(goalsRepo.lastWithdrawPin, '123456');
      expect(goalsRepo.lastWithdrawIdempotencyKey, isNotNull);
      expect(goalsRepo.lastWithdrawIdempotencyKey!.length, 36);
    });
  });
}
