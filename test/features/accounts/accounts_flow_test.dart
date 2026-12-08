import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/accounts/presentation/account_detail_screen.dart';
import 'package:demo_bank_app/features/accounts/presentation/accounts_screen.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_failure.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAccountRepository implements AccountRepository {
  _FakeAccountRepository(this.accounts);

  List<BankAccount> accounts;

  @override
  Future<List<BankAccount>> fetchAccounts() async => List.unmodifiable(accounts);

  @override
  Stream<void> watchAccountChanges(String userId) => const Stream.empty();

  @override
  Future<BankAccount> openAccount({
    required AccountType type,
    required CurrencyCode currency,
    String? nickname,
  }) async {
    final newAcc = BankAccount(
      id: 'acc-${accounts.length + 1}',
      userId: 'user-1',
      accountNo: '999888777',
      accountNumber: '999888777',
      nickname: nickname,
      type: type,
      status: AccountStatus.active,
      isPrimary: accounts.isEmpty,
      currency: currency,
      balance: Money.parse('0.00', currency),
      createdAt: DateTime(2026, 11, 13),
    );
    accounts.add(newAcc);
    return newAcc;
  }

  @override
  Future<void> updateNickname({
    required String accountId,
    required String nickname,
  }) async {
    final idx = accounts.indexWhere((a) => a.id == accountId);
    if (idx != -1) {
      accounts[idx] = accounts[idx].copyWith(nickname: nickname);
    }
  }

  @override
  Future<void> setPrimaryAccount({required String accountId}) async {
    for (var i = 0; i < accounts.length; i++) {
      accounts[i] = accounts[i].copyWith(isPrimary: accounts[i].id == accountId);
    }
  }

  @override
  Future<void> freezeAccount({
    required String accountId,
    required String pin,
  }) async {
    if (pin != '123456') {
      throw const AccountFailure(AccountFailureCode.wrongPin);
    }
    final idx = accounts.indexWhere((a) => a.id == accountId);
    if (idx != -1) {
      accounts[idx] = accounts[idx].copyWith(status: AccountStatus.frozen);
    }
  }

  @override
  Future<void> unfreezeAccount({
    required String accountId,
    required String pin,
  }) async {
    if (pin != '123456') {
      throw const AccountFailure(AccountFailureCode.wrongPin);
    }
    final idx = accounts.indexWhere((a) => a.id == accountId);
    if (idx != -1) {
      accounts[idx] = accounts[idx].copyWith(status: AccountStatus.active);
    }
  }

  @override
  Future<void> closeAccount({
    required String accountId,
    required String pin,
  }) async {
    if (pin != '123456') {
      throw const AccountFailure(AccountFailureCode.wrongPin);
    }
    final idx = accounts.indexWhere((a) => a.id == accountId);
    if (idx != -1) {
      final acc = accounts[idx];
      if (!acc.balance.isZero && !acc.balance.isNegative) {
        throw const AccountFailure(AccountFailureCode.positiveBalance);
      }
      accounts[idx] = acc.copyWith(
        status: AccountStatus.closed,
        isPrimary: false,
      );
    }
  }
}

class _NoopAuthRepository implements AuthRepository {
  @override
  Stream<String?> authUserIdStream() => const Stream.empty();
  @override
  String? currentUserId() => 'user-1';
  @override
  Future<UserProfile?> fetchProfile() async => UserProfile(
        id: 'user-1',
        fullName: 'Test User',
        hasPin: true,
        createdAt: DateTime(2026),
      );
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
  group('Core Banking - Money & BankAccount Models', () {
    test('Money formatBanking formats USD and KHR exact minor units', () {
      final usd = Money.parse('1250.00', CurrencyCode.usd);
      expect(usd.formatBanking(), '1,250.00 USD');

      final khr = Money.parse('5000000.00', CurrencyCode.khr);
      expect(khr.formatBanking(), '៛ 5,000,000');
    });

    test('BankAccount fromMap correctly maps minor units, type, status, and nickname', () {
      final map = {
        'id': 'acc-1',
        'user_id': 'user-1',
        'account_number': '111222333',
        'nickname': 'Savings Vault',
        'type': 'savings',
        'status': 'active',
        'is_primary': true,
        'currency': 'USD',
        'balance_minor': 125000,
        'created_at': '2026-11-13T10:00:00Z',
      };
      final account = BankAccount.fromMap(map);
      expect(account.id, 'acc-1');
      expect(account.nickname, 'Savings Vault');
      expect(account.type, AccountType.savings);
      expect(account.status, AccountStatus.active);
      expect(account.isPrimary, true);
      expect(account.maskedAccountNo, '111 ••• 333');
      expect(account.formattedAccountNo, '111 222 333');
      expect(account.balance.formatBanking(), '1,250.00 USD');
    });
  });

  group('Core Banking - Accounts Management Flows', () {
    late _FakeAccountRepository fakeRepo;
    late List<BankAccount> initialAccounts;

    setUp(() {
      initialAccounts = [
        BankAccount(
          id: 'acc-usd',
          userId: 'user-1',
          accountNo: '111222333',
          accountNumber: '111222333',
          nickname: 'Main USD',
          type: AccountType.savings,
          status: AccountStatus.active,
          isPrimary: true,
          currency: CurrencyCode.usd,
          balance: Money.parse('1250.00', CurrencyCode.usd),
          createdAt: DateTime(2026, 11, 10),
        ),
        BankAccount(
          id: 'acc-khr',
          userId: 'user-1',
          accountNo: '444555666',
          accountNumber: '444555666',
          nickname: 'Payroll KHR',
          type: AccountType.current,
          status: AccountStatus.active,
          isPrimary: false,
          currency: CurrencyCode.khr,
          balance: Money.parse('0.00', CurrencyCode.khr),
          createdAt: DateTime(2026, 11, 10),
        ),
      ];
      fakeRepo = _FakeAccountRepository(List.from(initialAccounts));
    });

    testWidgets('AccountsScreen lists all accounts with balance, badges, and nicknames', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountRepositoryProvider.overrideWithValue(fakeRepo),
            authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AccountsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My Accounts'), findsOneWidget);
      expect(find.text('Main USD'), findsOneWidget);
      expect(find.text('1,250.00 USD'), findsOneWidget);
      expect(find.text('Payroll KHR'), findsOneWidget);
      expect(find.text('Primary'), findsOneWidget);
      expect(find.text('Open New Account'), findsOneWidget);
    });

    testWidgets('AccountDetailScreen displays details, status, and freeze/close buttons', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountRepositoryProvider.overrideWithValue(fakeRepo),
            authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AccountDetailScreen(accountId: 'acc-usd'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Main USD'), findsAtLeastNWidgets(1));
      expect(find.text('1,250.00 USD'), findsOneWidget);
      expect(find.text('111 222 333'), findsOneWidget);
      expect(find.text('Freeze Account'), findsOneWidget);
      expect(find.text('Close Account'), findsOneWidget);
    });

    test('Account repository handles freeze, unfreeze, and zero-balance close', () async {
      // Freeze acc-usd with valid PIN
      await fakeRepo.freezeAccount(accountId: 'acc-usd', pin: '123456');
      expect(fakeRepo.accounts.firstWhere((a) => a.id == 'acc-usd').status, AccountStatus.frozen);

      // Unfreeze acc-usd with valid PIN
      await fakeRepo.unfreezeAccount(accountId: 'acc-usd', pin: '123456');
      expect(fakeRepo.accounts.firstWhere((a) => a.id == 'acc-usd').status, AccountStatus.active);

      // Closing acc-usd fails because balance is 1,250.00 USD > 0
      expect(
        () => fakeRepo.closeAccount(accountId: 'acc-usd', pin: '123456'),
        throwsA(isA<AccountFailure>().having((e) => e.code, 'code', AccountFailureCode.positiveBalance)),
      );

      // Closing acc-khr succeeds because balance is 0.00
      await fakeRepo.closeAccount(accountId: 'acc-khr', pin: '123456');
      expect(fakeRepo.accounts.firstWhere((a) => a.id == 'acc-khr').status, AccountStatus.closed);
    });
  });
}
