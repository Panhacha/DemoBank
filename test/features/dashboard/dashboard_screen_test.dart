import 'dart:async';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/domain/transaction_repository.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_screen.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _SignedInAuthController extends AuthController {
  @override
  Future<AuthStateSnapshot> build() async {
    return AuthStateSnapshot(
      status: AuthFlowStatus.authenticated,
      profile: UserProfile(
        id: 'u1',
        fullName: 'Sokha',
        hasPin: true,
        createdAt: DateTime(2026),
      ),
    );
  }
}

class _FakeAccountRepository implements AccountRepository {
  _FakeAccountRepository({required this.accounts});

  List<BankAccount> accounts;
  bool shouldThrow = false;
  final _changes = StreamController<void>.broadcast();

  void emitChange(List<BankAccount> updated) {
    accounts = updated;
    _changes.add(null);
  }

  @override
  Future<List<BankAccount>> fetchAccounts() async {
    if (shouldThrow) throw Exception('Accounts failed');
    return accounts;
  }

  @override
  Stream<void> watchAccountChanges(String userId) => _changes.stream;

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

class _FakeTransactionRepository implements TransactionRepository {
  _FakeTransactionRepository({required this.transactionsByAccount});

  Map<String, List<BankTransaction>> transactionsByAccount;
  bool shouldThrow = false;
  final _changes = StreamController<void>.broadcast();

  @override
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  }) async {
    if (shouldThrow) throw Exception('Transactions failed');
    return (transactionsByAccount[accountId] ?? const []).take(limit).toList();
  }

  @override
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  }) async {
    if (shouldThrow) throw Exception('Transactions failed');
    final accountId = filter.accountId;
    final all = accountId != null
        ? (transactionsByAccount[accountId] ?? const [])
        : transactionsByAccount.values.expand((l) => l).toList();
    return all.skip(offset).take(limit).toList();
  }

  @override
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async {
    final list = transactionsByAccount[accountId] ?? [];
    return list.isNotEmpty
        ? list.first
        : BankTransaction(
            id: 'mock-tx',
            fromAccount: null,
            toAccount: accountId,
            amount: amount,
            currency: amount.currency,
            type: TransactionType.deposit,
            status: TransactionStatus.success,
            createdAt: DateTime.now(),
          );
  }

  @override
  Future<BankTransaction> mockTransfer({
    required String fromAccountId,
    required String toAccount,
    required Money amount,
    String? counterpartyName,
    String? reference,
    String? note,
  }) async {
    final list = transactionsByAccount[fromAccountId] ?? [];
    return list.isNotEmpty
        ? list.first
        : BankTransaction(
            id: 'mock-tx-trf',
            fromAccount: fromAccountId,
            toAccount: toAccount,
            amount: amount,
            currency: amount.currency,
            type: TransactionType.transferOut,
            status: TransactionStatus.success,
            createdAt: DateTime.now(),
          );
  }

  @override
  Stream<void> watchTransactionChanges() => _changes.stream;
}

class _NoopAuthRepository implements AuthRepository {
  @override
  Stream<String?> authUserIdStream() => const Stream.empty();
  @override
  String? currentUserId() => 'u1';
  @override
  Future<UserProfile?> fetchProfile() async => null;
  @override
  Future<void> updateProfile({required String fullName, String? language}) async {}
  @override
  Future<void> setPin(String pin) async {}
  @override
  Future<void> signInWithEmail({required String email, required String password}) async {}
  @override
  Future<void> signOut() async {}
  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async =>
      const SignUpResult(requiresEmailConfirmation: false);
  @override
  Future<bool> verifyPin(String pin) async => true;
}

Widget _wrapDashboard({
  required _FakeAccountRepository accountRepo,
  required _FakeTransactionRepository txRepo,
}) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
      authControllerProvider.overrideWith(_SignedInAuthController.new),
      accountRepositoryProvider.overrideWithValue(accountRepo),
      transactionRepositoryProvider.overrideWithValue(txRepo),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const DashboardScreen(),
    ),
  );
}

void main() {
  final usdAccount = BankAccount(
    id: 'acc-usd',
    userId: 'u1',
    accountNo: '123456789',
    currency: CurrencyCode.usd,
    balance: Money.parse('1000.00', CurrencyCode.usd),
    createdAt: DateTime(2026),
  );

  final khrAccount = BankAccount(
    id: 'acc-khr',
    userId: 'u1',
    accountNo: '987654321',
    currency: CurrencyCode.khr,
    balance: Money.parse('4000000.00', CurrencyCode.khr),
    createdAt: DateTime(2026),
  );

  testWidgets('Dashboard displays balance, toggles visibility, switches USD/KHR, and updates on Realtime', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final accountRepo = _FakeAccountRepository(
      accounts: [usdAccount, khrAccount],
    );
    final txRepo = _FakeTransactionRepository(
      transactionsByAccount: {
        'acc-usd': [
          BankTransaction(
            id: 'tx-1',
            fromAccount: 'acc-usd',
            toAccount: 'acc-other',
            amount: Money.parse('25.50', CurrencyCode.usd),
            currency: CurrencyCode.usd,
            type: TransactionType.transfer,
            status: TransactionStatus.success,
            note: 'Coffee shop',
            createdAt: DateTime(2026, 11, 12, 9, 30),
          ),
        ],
        'acc-khr': const [],
      },
    );

    await tester.pumpWidget(
      _wrapDashboard(accountRepo: accountRepo, txRepo: txRepo),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hello, Sokha'), findsOneWidget);
    expect(find.text('1,000.00 USD'), findsAtLeastNWidgets(1));

    // Hide balance
    await tester.tap(find.byIcon(Icons.visibility_off_outlined).first);
    await tester.pumpAndSettle();
    expect(find.text('••••••'), findsAtLeastNWidgets(1));
    expect(find.text('1,000.00 USD'), findsNothing);

    // Show balance again (requires PIN)
    await tester.tap(find.byIcon(Icons.visibility_outlined).first);
    await tester.pumpAndSettle();
    for (final digit in ['1', '2', '3', '4', '5', '6']) {
      await tester.tap(find.text(digit).last);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('1,000.00 USD'), findsAtLeastNWidgets(1));

    // Scroll to see recent transactions
    await tester.scrollUntilVisible(
      find.text('Coffee shop'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Coffee shop'), findsOneWidget);
    expect(find.text(r'-$25.50'), findsOneWidget);

    // Realtime balance update on USD account
    accountRepo.emitChange([
      BankAccount(
        id: 'acc-usd',
        userId: 'u1',
        accountNo: '123456789',
        currency: CurrencyCode.usd,
        balance: Money.parse('1250.00', CurrencyCode.usd),
        createdAt: DateTime(2026),
      ),
      khrAccount,
    ]);
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.text('1,250.00 USD'), findsAtLeastNWidgets(1));

    // Switch to KHR account and verify empty transactions state
    final khrChip = find.widgetWithText(ChoiceChip, 'KHR');
    await tester.ensureVisible(khrChip);
    await tester.tap(khrChip);
    await tester.pumpAndSettle();
    expect(find.text('៛ 4,000,000'), findsAtLeastNWidgets(1));

    final emptyMsg = find.text('No transactions yet for this account.');
    await tester.scrollUntilVisible(
      emptyMsg,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(emptyMsg, findsOneWidget);
  });

  testWidgets('Dashboard renders error states with working retry', (
    WidgetTester tester,
  ) async {
    final accountRepo = _FakeAccountRepository(accounts: [usdAccount])
      ..shouldThrow = true;
    final txRepo = _FakeTransactionRepository(transactionsByAccount: const {});

    await tester.pumpWidget(
      _wrapDashboard(accountRepo: accountRepo, txRepo: txRepo),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not load your accounts.'), findsOneWidget);

    accountRepo.shouldThrow = false;
    await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
    await tester.pumpAndSettle();

    expect(find.text('1,000.00 USD'), findsAtLeastNWidgets(1));
  });
}

