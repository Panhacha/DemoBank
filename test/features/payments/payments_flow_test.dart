import 'dart:async';

import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/utils/money.dart';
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
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/payments/domain/payment_repository.dart';
import 'package:demo_bank_app/features/payments/presentation/bill_payment_screen.dart';
import 'package:demo_bank_app/features/payments/presentation/payment_providers.dart';
import 'package:demo_bank_app/features/payments/presentation/payment_receipt_screen.dart';
import 'package:demo_bank_app/features/payments/presentation/phone_top_up_screen.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:demo_bank_app/l10n/app_localizations_en.dart';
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
        fullName: 'Payment Tester',
        hasPin: true,
        createdAt: DateTime(2026),
      ),
    );
  }
}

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
  final _changes = StreamController<void>.broadcast();

  @override
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  }) async =>
      const [];

  @override
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  }) async =>
      const [];

  @override
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async {
    return BankTransaction(
      id: 'mock-tx-dep',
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
    return BankTransaction(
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

class _FakePaymentRepository implements PaymentRepository {
  _FakePaymentRepository();

  final List<Map<String, dynamic>> recordedPayments = [];

  @override
  Future<PaymentReceipt> executePayment({
    required String fromAccountId,
    required Money amount,
    required String type,
    required String biller,
    required String reference,
    required String pin,
  }) async {
    recordedPayments.add({
      'fromAccountId': fromAccountId,
      'amount': amount,
      'type': type,
      'biller': biller,
      'reference': reference,
      'pin': pin,
    });

    return PaymentReceipt(
      transactionId: 'TX-PAY-9988',
      billerName: biller,
      reference: reference,
      amount: amount,
      timestamp: DateTime.now(),
      isTopUp: type == 'top_up',
    );
  }
}

class _FakeSecureStorage implements SecureStorageService {
  @override
  Future<void> delete(String key) async {}
  @override
  Future<bool> isBiometricEnabled() async => false;
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> setBiometricEnabled(bool enabled) async {}
  @override
  Future<void> write(String key, String value) async {}
}

class _FakeBiometricService extends BiometricService {
  @override
  Future<bool> isBiometricAvailable() async => false;
  @override
  Future<bool> authenticate({required String localizedReason}) async => false;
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
  Future<bool> verifyPin(String pin) async => pin == '123456';
}

void main() {
  final l10n = AppLocalizationsEn();

  final account = BankAccount(
    id: 'acc-usd-1',
    userId: 'u1',
    accountNo: '123456789',
    currency: CurrencyCode.usd,
    balance: Money.parse('1000.00', CurrencyCode.usd),
    createdAt: DateTime(2026),
  );

  Widget buildTestApp({
    required Widget child,
    required _FakePaymentRepository payRepo,
  }) {
    return ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_SignedInAuthController.new),
        authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
        secureStorageProvider.overrideWithValue(_FakeSecureStorage()),
        biometricServiceProvider.overrideWithValue(_FakeBiometricService()),
        accountRepositoryProvider.overrideWithValue(_FakeAccountRepository([account])),
        transactionRepositoryProvider.overrideWithValue(_FakeTransactionRepository()),
        paymentRepositoryProvider.overrideWithValue(payRepo),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  testWidgets('PhoneTopUpScreen selects operator, preset amount, and completes flow', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final payRepo = _FakePaymentRepository();

    await tester.pumpWidget(
      buildTestApp(
        child: const PhoneTopUpScreen(),
        payRepo: payRepo,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.phoneTopUpTitle), findsOneWidget);
    expect(find.text('Smart'), findsOneWidget);
    expect(find.text('Cellcard'), findsOneWidget);

    // Select Cellcard
    await tester.tap(find.text('Cellcard'));
    await tester.pumpAndSettle();

    // Enter phone number
    await tester.enterText(find.byType(TextFormField).first, '012998877');
    await tester.pumpAndSettle();

    // Select $5.00 preset
    await tester.tap(find.text(r'$5.00'));
    await tester.pumpAndSettle();

    // Tap Top-Up Now
    await tester.ensureVisible(find.text(l10n.topUpButton));
    await tester.tap(find.text(l10n.topUpButton));
    await tester.pumpAndSettle();

    // Enters PIN in PinConfirmSheet
    for (final digit in ['1', '2', '3', '4', '5', '6']) {
      await tester.tap(find.text(digit).last);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(payRepo.recordedPayments.length, 1);
    expect(payRepo.recordedPayments.first['biller'], 'Cellcard');
    expect(payRepo.recordedPayments.first['reference'], '012998877');
    expect(payRepo.recordedPayments.first['type'], 'top_up');

    // Receipt is displayed
    expect(find.byType(PaymentReceiptScreen), findsOneWidget);
    expect(find.text(l10n.topUpSuccessTitle), findsOneWidget);
  });

  testWidgets('BillPaymentScreen enters reference and amount, and completes flow', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final payRepo = _FakePaymentRepository();

    await tester.pumpWidget(
      buildTestApp(
        child: const BillPaymentScreen(),
        payRepo: payRepo,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.billPaymentTitle), findsOneWidget);

    // Enter bill reference
    await tester.enterText(find.byType(TextFormField).first, 'MTR-12345');
    // Enter amount
    await tester.enterText(find.byType(TextFormField).last, '35.50');
    await tester.pumpAndSettle();

    // Tap Pay Bill
    await tester.ensureVisible(find.text(l10n.payBillButton));
    await tester.tap(find.text(l10n.payBillButton));
    await tester.pumpAndSettle();

    // Enters PIN in PinConfirmSheet
    for (final digit in ['1', '2', '3', '4', '5', '6']) {
      await tester.tap(find.text(digit).last);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(payRepo.recordedPayments.length, 1);
    expect(payRepo.recordedPayments.first['reference'], 'MTR-12345');
    expect(payRepo.recordedPayments.first['type'], 'bill_payment');

    expect(find.byType(PaymentReceiptScreen), findsOneWidget);
    expect(find.text(l10n.billPaySuccessTitle), findsOneWidget);
  });
}

