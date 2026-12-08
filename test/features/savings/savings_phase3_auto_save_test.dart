import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';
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
import 'package:demo_bank_app/features/savings/domain/auto_save_calculator.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_repository.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goal.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goals_repository.dart';
import 'package:demo_bank_app/features/savings/presentation/auto_save_history_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/auto_save_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/auto_save_rules_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/upsert_auto_save_rule_screen.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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
  final List<SavingsGoal> goals;
  @override
  Future<List<SavingsGoal>> fetchGoals({String? accountId}) async => goals;
  @override
  Future<SavingsGoal?> fetchGoalDetail(String goalId) async =>
      goals.where((g) => g.id == goalId).firstOrNull;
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
  }) async => throw UnimplementedError();
  @override
  Future<GoalOperationResult> depositToGoal({
    required String goalId,
    required String fromAccountId,
    required Money amount,
    required String idempotencyKey,
    String? note,
  }) async => throw UnimplementedError();
  @override
  Future<GoalOperationResult> withdrawFromGoal({
    required String goalId,
    required String toAccountId,
    required Money amount,
    required String idempotencyKey,
    String? pin,
    String? note,
  }) async => throw UnimplementedError();
  @override
  Future<GoalOperationResult> updateGoalStatus({
    required String goalId,
    required String action,
    String? pin,
  }) async => throw UnimplementedError();
  @override
  Stream<void> watchGoalChanges() => const Stream.empty();
}

class _FakeAutoSaveRepo implements AutoSaveRepository {
  _FakeAutoSaveRepo({
    this.rules = const [],
    this.runs = const [],
  });

  List<AutoSaveRule> rules;
  List<AutoSaveRun> runs;

  int upsertCalls = 0;
  String? lastUpsertPin;
  int runNowCalls = 0;
  String? lastRunIdempotencyKey;

  @override
  Future<List<AutoSaveRule>> fetchRules() async => rules;

  @override
  Future<List<AutoSaveRun>> fetchRuns({String? ruleId}) async {
    if (ruleId == null) return runs;
    return runs.where((r) => r.ruleId == ruleId).toList();
  }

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
    upsertCalls++;
    lastUpsertPin = pin;
    final created = AutoSaveRule(
      id: ruleId ?? 'rule-new-$upsertCalls',
      userId: 'u1',
      goalId: goalId,
      fromAccountId: fromAccountId,
      type: type,
      currency: amount.currency,
      amount: amount,
      percentBp: percentBp,
      frequency: frequency,
      status: AutoSaveStatus.active,
      minSourceBalance: minSourceBalance,
      maxPerRun: maxPerRun,
      nextRunAt: nextRunAt,
      createdAt: DateTime.now(),
      goalName: 'Emergency Fund',
      fromAccountLabel: 'Main USD',
    );
    rules = [created, ...rules];
    return created;
  }

  @override
  Future<AutoSaveRule> setRuleStatus({
    required String ruleId,
    required AutoSaveStatus status,
  }) async {
    final idx = rules.indexWhere((r) => r.id == ruleId);
    final old = rules[idx];
    final updated = AutoSaveRule(
      id: old.id,
      userId: old.userId,
      goalId: old.goalId,
      fromAccountId: old.fromAccountId,
      type: old.type,
      currency: old.currency,
      amount: old.amount,
      percentBp: old.percentBp,
      frequency: old.frequency,
      status: status,
      minSourceBalance: old.minSourceBalance,
      createdAt: old.createdAt,
      goalName: old.goalName,
      fromAccountLabel: old.fromAccountLabel,
    );
    rules = [...rules]..[idx] = updated;
    return updated;
  }

  @override
  Future<AutoSaveRunResult> runRuleNow({
    required String ruleId,
    required CurrencyCode currency,
    required String idempotencyKey,
  }) async {
    runNowCalls++;
    lastRunIdempotencyKey = idempotencyKey;
    return AutoSaveRunResult(
      status: AutoSaveRunStatus.success,
      amount: Money.parse('25.00', currency),
    );
  }

  @override
  Stream<void> watchAutoSaveChanges() => const Stream.empty();
}

void main() {
  group('AutoSaveCalculator (pure integer math & PIN threshold)', () {
    test('computes exact USD and KHR round-up and enforces daily cap', () {
      // $0.60 rounded to $1.00 => saves $0.40 (40 minor)
      expect(
        AutoSaveCalculator.computeRoundUpMinor(
          spendMinor: BigInt.from(60),
          stepMinor: BigInt.from(100),
        ),
        BigInt.from(40),
      );
      // Exact multiple ($2.00) => saves $0.00
      expect(
        AutoSaveCalculator.computeRoundUpMinor(
          spendMinor: BigInt.from(200),
          stepMinor: BigInt.from(100),
        ),
        BigInt.zero,
      );
      // 2,300 KHR (230,000 minor) rounded to 1,000 KHR (100,000 minor) => 700 KHR (70,000 minor)
      expect(
        AutoSaveCalculator.computeRoundUpMinor(
          spendMinor: BigInt.from(230000),
          stepMinor: BigInt.from(100000),
        ),
        BigInt.from(70000),
      );
      // Daily cap clamps savings ($0.40 clamped to remaining $0.15)
      expect(
        AutoSaveCalculator.computeRoundUpMinor(
          spendMinor: BigInt.from(60),
          stepMinor: BigInt.from(100),
          remainingDailyCapMinor: BigInt.from(15),
        ),
        BigInt.from(15),
      );
    });

    test('computes % of income with round half up and per-run cap', () {
      // $100.05 (10005 minor) * 10% (1000 bp) = 1000.5 -> rounds half up to 1001 ($10.01)
      expect(
        AutoSaveCalculator.computePercentOfIncomeMinor(
          incomeMinor: BigInt.from(10005),
          percentBp: 1000,
        ),
        BigInt.from(1001),
      );
      // Capped at $5.00 (500 minor)
      expect(
        AutoSaveCalculator.computePercentOfIncomeMinor(
          incomeMinor: BigInt.from(10005),
          percentBp: 1000,
          maxPerRunMinor: BigInt.from(500),
        ),
        BigInt.from(500),
      );
    });

    test('evaluates PIN requirement threshold accurately', () {
      // Fixed $50 USD -> no PIN
      expect(
        AutoSaveCalculator.requiresPinForRule(
          type: AutoSaveType.fixed,
          currency: CurrencyCode.usd,
          amountMinor: BigInt.from(5000),
          percentBp: 0,
        ),
        isFalse,
      );
      // Fixed $100 USD -> PIN required
      expect(
        AutoSaveCalculator.requiresPinForRule(
          type: AutoSaveType.fixed,
          currency: CurrencyCode.usd,
          amountMinor: BigInt.from(10000),
          percentBp: 0,
        ),
        isTrue,
      );
      // Percent 25% -> PIN required
      expect(
        AutoSaveCalculator.requiresPinForRule(
          type: AutoSaveType.percentOfIncome,
          currency: CurrencyCode.usd,
          amountMinor: BigInt.zero,
          percentBp: 2500,
        ),
        isTrue,
      );
    });
  });

  group('Auto Save Phase 3 UI flows (with AppTheme.dark)', () {
    testWidgets('AutoSaveRulesScreen renders rule, safety banner, and runs rule with UUID key',
        (tester) async {
      final rule = AutoSaveRule(
        id: 'r1',
        userId: 'u1',
        goalId: 'g1',
        fromAccountId: 'chk-1',
        type: AutoSaveType.fixed,
        currency: CurrencyCode.usd,
        amount: Money.parse('25.00', CurrencyCode.usd),
        percentBp: 0,
        frequency: AutoSaveFrequency.weekly,
        status: AutoSaveStatus.active,
        minSourceBalance: Money.parse('50.00', CurrencyCode.usd),
        nextRunAt: DateTime(2026, 12, 1),
        lastStatus: AutoSaveRunStatus.skipped,
        lastReason: 'BELOW_SAFETY_FLOOR',
        createdAt: DateTime(2026, 11, 1),
        goalName: 'Emergency Fund',
        fromAccountLabel: 'Main USD',
      );

      final repo = _FakeAutoSaveRepo(rules: [rule]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            autoSaveRepositoryProvider.overrideWithValue(repo),
            savingsGoalsRepositoryProvider.overrideWithValue(_FakeGoalsRepo(const [])),
            accountRepositoryProvider.overrideWithValue(_FakeAccountRepo(const [])),
            transactionRepositoryProvider.overrideWithValue(_FakeTxRepo()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const AutoSaveRulesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Emergency Fund'), findsOneWidget);
      expect(find.textContaining('25.00 USD'), findsOneWidget);
      expect(find.textContaining('Safety floor'), findsOneWidget);
      expect(find.textContaining('Would drop below safety floor'), findsOneWidget);

      await tester.tap(find.text('Run Now'));
      await tester.pumpAndSettle();

      expect(repo.runNowCalls, 1);
      expect(repo.lastRunIdempotencyKey, isNotNull);
      expect(repo.lastRunIdempotencyKey!.length, 36);
    });

    testWidgets(r'UpsertAutoSaveRuleScreen requires PIN when amount >= $100 threshold',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final checkingUsd = BankAccount(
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
        id: 'g1',
        userId: 'u1',
        accountId: 'sav-1',
        name: 'Emergency Fund',
        icon: 'emergency',
        colorHex: '#10B981',
        target: Money.parse('1000.00', CurrencyCode.usd),
        saved: Money.parse('100.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        status: SavingsGoalStatus.active,
        createdAt: DateTime(2026),
      );

      final autoRepo = _FakeAutoSaveRepo();

      final router = GoRouter(
        initialLocation: '/new',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('Root'))),
          GoRoute(
            path: '/new',
            builder: (_, _) => const UpsertAutoSaveRuleScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            accountRepositoryProvider.overrideWithValue(_FakeAccountRepo([checkingUsd])),
            transactionRepositoryProvider.overrideWithValue(_FakeTxRepo()),
            savingsGoalsRepositoryProvider.overrideWithValue(_FakeGoalsRepo([goal])),
            autoSaveRepositoryProvider.overrideWithValue(autoRepo),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
            biometricServiceProvider.overrideWithValue(_TestBiometricService()),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.dark,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter $150.00 (>= $100 threshold -> requires PIN)
      await tester.enterText(find.byType(TextFormField).first, '150.00');
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('Confirm with PIN & Save'), findsOneWidget);

      await tester.ensureVisible(find.text('Confirm with PIN & Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm with PIN & Save'));
      await tester.pumpAndSettle();

      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(autoRepo.upsertCalls, 1);
      expect(autoRepo.lastUpsertPin, '123456');
    });

    testWidgets('AutoSaveHistoryScreen renders runs and filters by Skipped',
        (tester) async {
      final runs = [
        AutoSaveRun(
          id: 'run-1',
          ruleId: 'r1',
          goalId: 'g1',
          fromAccountId: 'chk-1',
          amount: Money.parse('0.40', CurrencyCode.usd),
          status: AutoSaveRunStatus.success,
          createdAt: DateTime(2026, 11, 18, 10, 0),
          goalName: 'Coffee Fund',
          ruleType: AutoSaveType.roundUp,
        ),
        AutoSaveRun(
          id: 'run-2',
          ruleId: 'r1',
          goalId: 'g1',
          fromAccountId: 'chk-1',
          amount: Money.fromMinorUnits(BigInt.zero, CurrencyCode.usd),
          status: AutoSaveRunStatus.skipped,
          reason: 'DAILY_CAP_REACHED',
          createdAt: DateTime(2026, 11, 18, 11, 0),
          goalName: 'Coffee Fund',
          ruleType: AutoSaveType.roundUp,
        ),
      ];

      final autoRepo = _FakeAutoSaveRepo(runs: runs);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            autoSaveRepositoryProvider.overrideWithValue(autoRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const AutoSaveHistoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('+0.40 USD'), findsOneWidget);
      expect(find.textContaining('Daily round-up cap reached'), findsOneWidget);

      await tester.tap(find.text('Skipped').first);
      await tester.pumpAndSettle();

      expect(find.text('+0.40 USD'), findsNothing);
      expect(find.textContaining('Daily round-up cap reached'), findsOneWidget);
    });
  });
}
