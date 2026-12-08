import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/analytics/presentation/analytics_screen.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/domain/transaction_repository.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:demo_bank_app/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAccountRepository implements AccountRepository {
  _FakeAccountRepository(this.accounts);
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

class _FakeTransactionRepository implements TransactionRepository {
  _FakeTransactionRepository(this.transactions);
  final List<BankTransaction> transactions;

  @override
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  }) async =>
      transactions.take(limit).toList();

  @override
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  }) async =>
      transactions;

  @override
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async =>
      transactions.first;

  @override
  Future<BankTransaction> mockTransfer({
    required String fromAccountId,
    required String toAccount,
    required Money amount,
    String? counterpartyName,
    String? reference,
    String? note,
  }) async =>
      transactions.first;

  @override
  Stream<void> watchTransactionChanges() => const Stream.empty();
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

void main() {
  final l10n = AppLocalizationsEn();

  testWidgets('AnalyticsScreen displays KPI cards and bar chart', (tester) async {
    final account = BankAccount(
      id: 'acc-usd',
      userId: 'u1',
      accountNo: '123456789',
      currency: CurrencyCode.usd,
      balance: Money.parse('1000.00', CurrencyCode.usd),
      createdAt: DateTime(2026),
    );

    final tx1 = BankTransaction(
      id: 'tx-1',
      fromAccount: 'acc-usd',
      toAccount: 'other',
      amount: Money.parse('25.00', CurrencyCode.usd),
      currency: CurrencyCode.usd,
      type: TransactionType.transfer,
      status: TransactionStatus.success,
      note: 'Groceries',
      createdAt: DateTime.now(),
    );

    final tx2 = BankTransaction(
      id: 'tx-2',
      fromAccount: null,
      toAccount: 'acc-usd',
      amount: Money.parse('100.00', CurrencyCode.usd),
      currency: CurrencyCode.usd,
      type: TransactionType.qrPayment,
      status: TransactionStatus.success,
      note: 'Salary bonus',
      createdAt: DateTime.now(),
    );

    final txRepo = _FakeTransactionRepository([tx1, tx2]);
    final accRepo = _FakeAccountRepository([account]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
          accountRepositoryProvider.overrideWithValue(accRepo),
          transactionRepositoryProvider.overrideWithValue(txRepo),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AnalyticsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.analyticsTitle), findsOneWidget);
    expect(find.text(l10n.totalSpentLabel), findsOneWidget);
    expect(find.text(l10n.totalReceivedLabel), findsOneWidget);
    expect(find.text(l10n.netBalanceLabel), findsOneWidget);

    // Verify values calculated properly:
    // Total spent: $25.00, Total received: $100.00, Net change: $75.00
    expect(find.text(r'$25.00'), findsOneWidget);
    expect(find.text(r'$100.00'), findsOneWidget);
    expect(find.text(r'$75.00'), findsOneWidget);
    expect(find.text('Groceries'), findsOneWidget);
  });
}

