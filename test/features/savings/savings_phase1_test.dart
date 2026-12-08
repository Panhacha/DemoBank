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
import 'package:demo_bank_app/features/savings/domain/savings_account_summary.dart';
import 'package:demo_bank_app/features/savings/domain/savings_interest_calculator.dart';
import 'package:demo_bank_app/features/savings/domain/savings_product.dart';
import 'package:demo_bank_app/features/savings/domain/savings_repository.dart';
import 'package:demo_bank_app/features/savings/presentation/open_savings_account_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_home_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_providers.dart';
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

class _FakeSavingsRepo implements SavingsRepository {
  _FakeSavingsRepo({
    required this.products,
    required this.savingsAccounts,
  });

  final List<SavingsProduct> products;
  List<SavingsAccountSummary> savingsAccounts;
  String? lastIdempotencyKey;
  int openCalls = 0;

  @override
  Future<List<SavingsProduct>> fetchProducts() async => products;

  @override
  Future<List<SavingsAccountSummary>> fetchSavingsAccounts() async =>
      savingsAccounts;

  @override
  Future<SavingsAccountSummary?> fetchSavingsAccountDetail(
    String accountId,
  ) async =>
      savingsAccounts.where((s) => s.account.id == accountId).firstOrNull;

  @override
  Future<List<BankTransaction>> fetchInterestHistory(String accountId) async =>
      const [];

  @override
  Future<SavingsAccountSummary> openSavingsAccount({
    required String productId,
    required Money initialDeposit,
    required String fromAccountId,
    required String pin,
    required String idempotencyKey,
    String? nickname,
  }) async {
    openCalls++;
    lastIdempotencyKey = idempotencyKey;
    final product = products.firstWhere((p) => p.id == productId);
    final summary = SavingsAccountSummary(
      account: BankAccount(
        id: 'sav-new-1',
        userId: 'u1',
        accountNo: '999888777',
        nickname: nickname?.isNotEmpty == true ? nickname : product.nameEn,
        type: AccountType.savings,
        currency: product.currency,
        balance: initialDeposit,
        availableBalance: initialDeposit,
        createdAt: DateTime(2026),
      ),
      product: product,
      openedAt: DateTime(2026),
      accruedInterest: Money.fromMinorUnits(BigInt.zero, product.currency),
    );
    savingsAccounts = [summary, ...savingsAccounts];
    return summary;
  }

  @override
  Future<SimulatedInterestResult> simulateDemoInterestPayout({
    required String accountId,
    required CurrencyCode currency,
    int days = 30,
  }) async => SimulatedInterestResult(
        credited: Money.fromMinorUnits(BigInt.from(300), currency),
        newBalance: Money.fromMinorUnits(BigInt.from(100300), currency),
        reference: 'INT-TEST0001',
      );

  @override
  Stream<void> watchSavingsChanges() => const Stream.empty();
}

void main() {
  final flexUsd = SavingsProduct(
    id: 'prod-1',
    code: 'SAV_USD_FLEX',
    nameKm: 'សន្សំបត់បែន USD',
    nameEn: 'Flexi Savings USD',
    currency: CurrencyCode.usd,
    annualRateBp: 350,
    minOpening: Money.parse('10.00', CurrencyCode.usd),
    minBalance: Money.parse('5.00', CurrencyCode.usd),
    interestPayout: InterestPayoutFrequency.monthly,
  );

  group('SavingsInterestCalculator (integer math, round half up)', () {
    test('computes daily interest for USD with round half up', () {
      // $1,000.00 (100000 minor) * 350 bp = 35,000,000
      // (35,000,000 + 1,825,000) ~/ 3,650,000 = 36,825,000 ~/ 3,650,000 = 10 ($0.10/day)
      final daily = SavingsInterestCalculator.computeDailyInterestMinor(
        balanceMinor: BigInt.from(100000),
        annualRateBp: 350,
        minBalanceMinor: BigInt.from(500),
      );
      expect(daily, BigInt.from(10));

      final est30 = SavingsInterestCalculator.estimateMonthlyInterest(
        balance: Money.parse('1000.00', CurrencyCode.usd),
        annualRateBp: 350,
        minBalance: Money.parse('5.00', CurrencyCode.usd),
      );
      expect(est30.minorUnits, BigInt.from(300)); // $3.00
    });

    test('rounds exact half up (1,825,000 / 3,650,000 = 0.5 -> 1)', () {
      // 3650 * 500 = 1,825,000 -> exact 0.5 minor unit -> rounds UP to 1
      final daily = SavingsInterestCalculator.computeDailyInterestMinor(
        balanceMinor: BigInt.from(3650),
        annualRateBp: 500,
      );
      expect(daily, BigInt.from(1));

      // 3649 * 500 = 1,824,500 -> < 0.5 -> rounds DOWN to 0
      final belowHalf = SavingsInterestCalculator.computeDailyInterestMinor(
        balanceMinor: BigInt.from(3649),
        annualRateBp: 500,
      );
      expect(belowHalf, BigInt.zero);
    });

    test('returns 0 when below min balance or non-positive balance', () {
      expect(
        SavingsInterestCalculator.computeDailyInterestMinor(
          balanceMinor: BigInt.from(400),
          annualRateBp: 350,
          minBalanceMinor: BigInt.from(500),
        ),
        BigInt.zero,
      );
      expect(
        SavingsInterestCalculator.computeDailyInterestMinor(
          balanceMinor: BigInt.zero,
          annualRateBp: 350,
        ),
        BigInt.zero,
      );
    });

    test('handles large KHR balances in pure integer math without float loss', () {
      // 10,000,000 KHR (1,000,000,000 minor) @ 6.75% (675 bp)
      // (1,000,000,000 * 675 + 1,825,000) ~/ 3,650,000 = 184,932 minor = 1,849.32 KHR/day
      final dailyKhr = SavingsInterestCalculator.computeDailyInterestMinor(
        balanceMinor: BigInt.from(1000000000),
        annualRateBp: 675,
      );
      expect(dailyKhr, BigInt.from(184932));
    });
  });

  group('Savings Phase 1 UI flows', () {
    testWidgets('SavingsHomeScreen displays savings account, APR, and low-balance warning',
        (tester) async {
      final lowSummary = SavingsAccountSummary(
        account: BankAccount(
          id: 'sav-1',
          userId: 'u1',
          accountNo: '222333444',
          nickname: 'Rainy Day',
          type: AccountType.savings,
          currency: CurrencyCode.usd,
          balance: Money.parse('3.00', CurrencyCode.usd), // below $5 min
          availableBalance: Money.parse('3.00', CurrencyCode.usd),
          createdAt: DateTime(2026),
        ),
        product: flexUsd,
        openedAt: DateTime(2026),
        accruedInterest: Money.parse('0.25', CurrencyCode.usd),
      );

      final repo = _FakeSavingsRepo(
        products: [flexUsd],
        savingsAccounts: [lowSummary],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            savingsRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SavingsHomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rainy Day'), findsOneWidget);
      expect(find.text('3.50% APR'), findsOneWidget);
      expect(find.text('+0.25 USD'), findsOneWidget);
      expect(find.textContaining('Below minimum balance'), findsOneWidget);
    });

    testWidgets('OpenSavingsAccountScreen opens savings account with PIN & idempotency key',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final checkingUsd = BankAccount(
        id: 'acc-1',
        userId: 'u1',
        accountNo: '111222333',
        currency: CurrencyCode.usd,
        balance: Money.parse('500.00', CurrencyCode.usd),
        availableBalance: Money.parse('500.00', CurrencyCode.usd),
        createdAt: DateTime(2026),
      );

      final savingsRepo = _FakeSavingsRepo(
        products: [flexUsd],
        savingsAccounts: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            accountRepositoryProvider
                .overrideWithValue(_FakeAccountRepo([checkingUsd])),
            transactionRepositoryProvider.overrideWithValue(_FakeTxRepo()),
            savingsRepositoryProvider.overrideWithValue(savingsRepo),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
            biometricServiceProvider.overrideWithValue(_TestBiometricService()),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: OpenSavingsAccountScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Flexi Savings USD'), findsOneWidget);

      // Tap Review & Continue
      await tester.ensureVisible(find.text('Review & Continue'));
      await tester.tap(find.text('Review & Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Savings Account'), findsOneWidget);

      // Tap Confirm with PIN & Open
      await tester.tap(find.text('Confirm with PIN & Open'));
      await tester.pumpAndSettle();

      // Enter 6-digit PIN 123456
      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(savingsRepo.openCalls, 1);
      expect(savingsRepo.lastIdempotencyKey, isNotNull);
      expect(savingsRepo.lastIdempotencyKey!.length, 36); // UUID v4
      expect(find.text('Savings Account Opened!'), findsOneWidget);
      expect(find.text('999 888 777'), findsOneWidget);
    });
  });
}

