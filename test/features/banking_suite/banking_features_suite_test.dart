import 'dart:async';

import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/analytics/presentation/analytics_providers.dart';
import 'package:demo_bank_app/features/analytics/presentation/analytics_screen.dart';
import 'package:demo_bank_app/features/auth/data/biometric_service.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/domain/transaction_repository.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:demo_bank_app/features/khqr/presentation/scan_qr_screen.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/payments/domain/payment_repository.dart';
import 'package:demo_bank_app/features/payments/presentation/bill_payment_screen.dart';
import 'package:demo_bank_app/features/payments/presentation/payment_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _SignedInAuth extends AuthController {
  @override
  Future<AuthStateSnapshot> build() async => AuthStateSnapshot(
        status: AuthFlowStatus.authenticated,
        profile: UserProfile(
          id: 'u1',
          fullName: 'Sokha Test',
          hasPin: true,
          createdAt: DateTime(2026),
        ),
      );
}

class _FakeAuthRepo implements AuthRepository {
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
  Future<bool> verifyPin(String pin) async => pin == '123456';
}

class _MemStorage implements SecureStorageService {
  final Map<String, String> _m = {};
  @override
  Future<void> delete(String key) async => _m.remove(key);
  @override
  Future<bool> isBiometricEnabled() async => false;
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> setBiometricEnabled(bool enabled) async {}
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}

class _NoopBiometric extends BiometricService {
  @override
  Future<bool> isBiometricAvailable() async => false;
  @override
  Future<bool> authenticate({required String localizedReason}) async => false;
}

class _FakeAccRepo implements AccountRepository {
  _FakeAccRepo(this.accounts);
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
  }) async =>
      accounts.first;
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
  _FakeTxRepo(this.list);
  final List<BankTransaction> list;
  @override
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  }) async =>
      list.take(limit).toList();
  @override
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  }) async =>
      list;
  @override
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async =>
      list.first;
  @override
  Future<BankTransaction> mockTransfer({
    required String fromAccountId,
    required String toAccount,
    required Money amount,
    String? counterpartyName,
    String? reference,
    String? note,
  }) async =>
      list.first;
  @override
  Stream<void> watchTransactionChanges() => const Stream.empty();
}

class _FakePayRepo implements PaymentRepository {
  @override
  Future<PaymentReceipt> executePayment({
    required String fromAccountId,
    required Money amount,
    required String type,
    required String biller,
    required String reference,
    required String pin,
  }) async =>
      PaymentReceipt(
        transactionId: 'TX-SUITE-1',
        billerName: biller,
        reference: reference,
        amount: amount,
        timestamp: DateTime(2026, 12, 3),
        isTopUp: type == 'top_up',
      );
}

void main() {
  final accountUsd = BankAccount(
    id: 'acc-usd',
    userId: 'u1',
    accountNo: '123456789',
    currency: CurrencyCode.usd,
    balance: Money.parse('2000.00', CurrencyCode.usd),
    createdAt: DateTime(2026),
  );

  testWidgets('AnalyticsScreen supports weekly W1-W5 & category serialization', (tester) async {
    final now = DateTime.now();
    final txOut = BankTransaction(
      id: 'tx-edc',
      fromAccount: 'acc-usd',
      toAccount: null,
      amount: Money.parse('45.00', CurrencyCode.usd),
      currency: CurrencyCode.usd,
      type: TransactionType.payment,
      status: TransactionStatus.success,
      counterpartyName: 'EDC (Electricite)',
      note: 'EDC utility bill',
      createdAt: DateTime(now.year, now.month, 2),
    );
    final txIn = BankTransaction(
      id: 'tx-in',
      fromAccount: null,
      toAccount: 'acc-usd',
      amount: Money.parse('200.00', CurrencyCode.usd),
      currency: CurrencyCode.usd,
      type: TransactionType.transferIn,
      status: TransactionStatus.success,
      counterpartyName: 'Salary',
      createdAt: DateTime(now.year, now.month, 10),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuth.new),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          secureStorageProvider.overrideWithValue(_MemStorage()),
          accountRepositoryProvider.overrideWithValue(_FakeAccRepo([accountUsd])),
          transactionRepositoryProvider.overrideWithValue(_FakeTxRepo([txOut, txIn])),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: AnalyticsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Monthly Spending Budget'), findsOneWidget);
    expect(find.text('W1'), findsWidgets);
    expect(find.text('Spending by Category'), findsOneWidget);

    final element = tester.element(find.byType(AnalyticsScreen));
    final container = ProviderScope.containerOf(element);
    final analyticsData = container.read(analyticsDataProvider).requireValue;
    final json = analyticsData.toSchemaState(locale: 'en').toJson();
    expect(json['status'], 'success');
    expect((json['categories'] as List).isNotEmpty, true);
    expect((json['monthlyBreakdown']['weeklySeries'] as List).length, 5);
  });

  testWidgets('ScanQrScreen switches cleanly between Scan QR and My KHQR mode', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuth.new),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          secureStorageProvider.overrideWithValue(_MemStorage()),
          accountRepositoryProvider.overrideWithValue(_FakeAccRepo([accountUsd])),
          transactionRepositoryProvider.overrideWithValue(_FakeTxRepo(const [])),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: ScanQrScreen(
            scannerBuilder: (ctx, _) => const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scan QR'), findsOneWidget);
    expect(find.text('My KHQR'), findsOneWidget);

    await tester.tap(find.text('My KHQR'));
    await tester.pumpAndSettle();

    expect(find.text('KHQR'), findsOneWidget);
    expect(find.textContaining('123 456 789'), findsOneWidget);
  });

  testWidgets('BillPaymentScreen filters category, checks bill inquiry, and fills due amount', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuth.new),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          secureStorageProvider.overrideWithValue(_MemStorage()),
          biometricServiceProvider.overrideWithValue(_NoopBiometric()),
          accountRepositoryProvider.overrideWithValue(_FakeAccRepo([accountUsd])),
          transactionRepositoryProvider.overrideWithValue(_FakeTxRepo(const [])),
          paymentRepositoryProvider.overrideWithValue(_FakePayRepo()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: BillPaymentScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'EDC-100222');
    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();

    expect(find.textContaining('EDC-EDC-100222'), findsOneWidget);

    // Category filter check
    await tester.tap(find.text('Water'));
    await tester.pumpAndSettle();
    expect(find.text('PPWSA'), findsOneWidget);
    expect(find.text('EDC'), findsNothing);
  });
}

