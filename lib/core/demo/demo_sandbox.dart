import 'dart:async';
import 'dart:math';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/domain/auth_failure.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_failure.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/domain/transaction_repository.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:demo_bank_app/features/qr_login/domain/qr_login_failure.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/payments/domain/payment_repository.dart';
import 'package:demo_bank_app/features/qr_login/domain/qr_login_repository.dart';
import 'package:demo_bank_app/features/transfer/domain/recipient_lookup.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_contact.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_recipient.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_limit.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// In-memory demo sandbox used when `AppConfig.allowAnyLogin` allows signing in
/// with any email/gmail and any password without blocking on Supabase Auth.
///
/// Supports USD/KHR accounts, PIN verification/change (default PIN: `123456`),
/// recipient lookup, transfers, transaction history, saved contacts, and QR login.
class DemoSandboxRepository
    implements
        AuthRepository,
        AccountRepository,
        TransactionRepository,
        TransferRepository,
        QrLoginRepository,
        PaymentRepository {
  DemoSandboxRepository() {
    _resetData(email: 'demo@gmail.com');
  }

  static const String _userId = 'demo-user-1';
  static const String _usdAccountId = 'demo-acc-usd';
  static const String _khrAccountId = 'demo-acc-khr';

  final _authStream = StreamController<String?>.broadcast();
  final _accountChanges = StreamController<void>.broadcast();
  final _transactionChanges = StreamController<void>.broadcast();

  UserProfile? _profile;
  String _pin = '123456';
  int _failedPinAttempts = 0;
  int _txCounter = 1;

  late List<BankAccount> _accounts;
  late List<BankTransaction> _transactions;
  late List<SavedContact> _contacts;
  late List<SavedRecipient> _savedRecipients;
  late Map<String, RecipientLookup> _directory;
  final Map<String, String> _idempotencyRecord = {};
  BigInt _usedTodayUsdMinor = BigInt.zero;
  BigInt _usedTodayKhrMinor = BigInt.zero;

  void _resetData({required String email}) {
    final trimmed = email.trim();
    final rawName = trimmed.contains('@')
        ? trimmed.split('@').first
        : (trimmed.isEmpty ? 'Demo User' : trimmed);
    final displayName = rawName.isEmpty ? 'Demo User' : rawName;

    _profile = UserProfile(
      id: _userId,
      fullName: displayName,
      hasPin: true,
      createdAt: DateTime.now(),
      email: trimmed.isEmpty ? 'demo@gmail.com' : trimmed,
    );
    _pin = '123456';
    _failedPinAttempts = 0;

    final now = DateTime.now();
    _accounts = [
      BankAccount(
        id: _usdAccountId,
        userId: _userId,
        accountNo: '111222333',
        accountNumber: '111222333',
        nickname: 'Main Savings USD',
        type: AccountType.savings,
        status: AccountStatus.active,
        isPrimary: true,
        currency: CurrencyCode.usd,
        balance: Money.parse('1000.00', CurrencyCode.usd),
        availableBalance: Money.parse('950.00', CurrencyCode.usd),
        createdAt: now.subtract(const Duration(days: 30)),
      ),
      BankAccount(
        id: _khrAccountId,
        userId: _userId,
        accountNo: '444555666',
        accountNumber: '444555666',
        nickname: 'Payroll KHR',
        type: AccountType.savings,
        status: AccountStatus.active,
        isPrimary: false,
        currency: CurrencyCode.khr,
        balance: Money.parse('4000000.00', CurrencyCode.khr),
        availableBalance: Money.parse('4000000.00', CurrencyCode.khr),
        createdAt: now.subtract(const Duration(days: 30)),
      ),
    ];

    _directory = {
      '111222333': RecipientLookup(
        accountNo: '111222333',
        ownerName: displayName,
        currency: CurrencyCode.usd,
      ),
      '444555666': RecipientLookup(
        accountNo: '444555666',
        ownerName: displayName,
        currency: CurrencyCode.khr,
      ),
      '333333333': const RecipientLookup(
        accountNo: '333333333',
        ownerName: 'Dara Chan',
        currency: CurrencyCode.usd,
      ),
      '555555555': const RecipientLookup(
        accountNo: '555555555',
        ownerName: 'Vanna Sok',
        currency: CurrencyCode.usd,
      ),
      '888999000': const RecipientLookup(
        accountNo: '888999000',
        ownerName: 'Bopha Keo',
        currency: CurrencyCode.usd,
      ),
      '777888999': const RecipientLookup(
        accountNo: '777888999',
        ownerName: 'Sophea Meng',
        currency: CurrencyCode.khr,
      ),
      '666777888': const RecipientLookup(
        accountNo: '666777888',
        ownerName: 'Rathana Sim',
        currency: CurrencyCode.khr,
      ),
    };

    _contacts = [
      SavedContact(
        id: 'demo-contact-1',
        userId: _userId,
        contactName: 'Dara Chan',
        accountNo: '333333333',
        createdAt: DateTime.now().subtract(const Duration(days: 7)),
      ),
      SavedContact(
        id: 'demo-contact-2',
        userId: _userId,
        contactName: 'Vanna Sok',
        accountNo: '555555555',
        createdAt: DateTime.now().subtract(const Duration(days: 5)),
      ),
      SavedContact(
        id: 'demo-contact-3',
        userId: _userId,
        contactName: 'Sophea Meng',
        accountNo: '777888999',
        createdAt: DateTime.now().subtract(const Duration(days: 3)),
      ),
      SavedContact(
        id: 'demo-contact-4',
        userId: _userId,
        contactName: 'Bopha Keo',
        accountNo: '888999000',
        createdAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
    ];

    _savedRecipients = [
      SavedRecipient(
        id: 'demo-rec-1',
        userId: _userId,
        type: RecipientType.internal,
        accountNumber: '333333333',
        accountName: 'Dara Chan',
        nickname: 'Dara (Friend)',
        isFavorite: true,
        createdAt: now.subtract(const Duration(days: 7)),
      ),
      SavedRecipient(
        id: 'demo-rec-2',
        userId: _userId,
        type: RecipientType.internal,
        accountNumber: '555555555',
        accountName: 'Vanna Sok',
        nickname: 'Vanna',
        isFavorite: false,
        createdAt: now.subtract(const Duration(days: 5)),
      ),
      SavedRecipient(
        id: 'demo-rec-3',
        userId: _userId,
        type: RecipientType.internal,
        accountNumber: '777888999',
        accountName: 'Sophea Meng',
        nickname: 'Sophea',
        isFavorite: true,
        createdAt: now.subtract(const Duration(days: 3)),
      ),
    ];

    _idempotencyRecord.clear();
    _usedTodayUsdMinor = BigInt.zero;
    _usedTodayKhrMinor = BigInt.zero;

    final y = now.year;
    final m = now.month;

    _transactions = [
      // Week 1 (Days 1 - 7)
      BankTransaction(
        id: 'demo-tx-w1-dep-usd',
        accountId: _usdAccountId,
        fromAccount: null,
        toAccount: '111222333',
        amount: Money.parse('1000.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        type: TransactionType.deposit,
        status: TransactionStatus.success,
        counterpartyName: 'ប្រាក់បៀវត្សរ៍ប្រចាំខែ (Monthly Salary)',
        counterpartyAccount: 'ACLEDA Payroll',
        reference: 'SALARY-01',
        balanceAfter: Money.parse('1000.00', CurrencyCode.usd),
        createdAt: DateTime(y, m, 2, 9, 30),
        note: 'Monthly salary deposit',
      ),
      BankTransaction(
        id: 'demo-tx-w1-dep-khr',
        accountId: _khrAccountId,
        fromAccount: null,
        toAccount: '444555666',
        amount: Money.parse('4000000.00', CurrencyCode.khr),
        currency: CurrencyCode.khr,
        type: TransactionType.deposit,
        status: TransactionStatus.success,
        counterpartyName: 'ប្រាក់ឧបត្ថម្ភប្រចាំខែ (KHR Allowance)',
        counterpartyAccount: 'Govt Allowance',
        reference: 'ALLOWANCE-01',
        balanceAfter: Money.parse('4000000.00', CurrencyCode.khr),
        createdAt: DateTime(y, m, 2, 9, 35),
        note: 'KHR salary allowance',
      ),
      BankTransaction(
        id: 'demo-tx-w1-exp-usd',
        accountId: _usdAccountId,
        fromAccount: '111222333',
        toAccount: 'MERCHANT-LUCKY-01',
        amount: Money.parse('45.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        type: TransactionType.payment,
        status: TransactionStatus.success,
        counterpartyName: 'ផ្សារទំនើប ឡាក់គី (Lucky Supermarket)',
        counterpartyAccount: 'MERCHANT-LUCKY-01',
        reference: 'BILL-LUCKY-991',
        balanceAfter: Money.parse('955.00', CurrencyCode.usd),
        createdAt: DateTime(y, m, 5, 14, 20),
        note: 'Supermarket groceries',
      ),
      BankTransaction(
        id: 'demo-tx-w1-exp-khr',
        accountId: _khrAccountId,
        fromAccount: '444555666',
        toAccount: 'EDC-BILL-77291',
        amount: Money.parse('350000.00', CurrencyCode.khr),
        currency: CurrencyCode.khr,
        type: TransactionType.payment,
        status: TransactionStatus.success,
        counterpartyName: 'អគ្គិសនីកម្ពុជា EDC (Electricity)',
        counterpartyAccount: 'EDC-BILL-77291',
        reference: 'EDC-88231',
        balanceAfter: Money.parse('3650000.00', CurrencyCode.khr),
        createdAt: DateTime(y, m, 6, 11, 10),
        note: 'Electricite du Cambodge bill',
      ),

      // Week 2 (Days 8 - 14)
      BankTransaction(
        id: 'demo-tx-w2-inc-usd',
        accountId: _usdAccountId,
        fromAccount: '012987654',
        toAccount: '111222333',
        amount: Money.parse('200.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        type: TransactionType.transferIn,
        status: TransactionStatus.success,
        counterpartyName: 'គម្រោង Freelance UX/UI',
        counterpartyAccount: '012987654',
        reference: 'TRF-FREE-22',
        balanceAfter: Money.parse('1155.00', CurrencyCode.usd),
        createdAt: DateTime(y, m, 9, 16, 45),
        note: 'Design project freelance bonus',
      ),
      BankTransaction(
        id: 'demo-tx-w2-exp-usd',
        accountId: _usdAccountId,
        fromAccount: '111222333',
        toAccount: '333333333',
        amount: Money.parse('65.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        type: TransactionType.payment,
        status: TransactionStatus.success,
        counterpartyName: 'Brown Coffee & Bakery',
        counterpartyAccount: 'BROWN-TK-08',
        reference: 'BROWN-089',
        balanceAfter: Money.parse('1090.00', CurrencyCode.usd),
        createdAt: DateTime(y, m, 11, 19, 0),
        note: 'Dining with friends',
      ),
      BankTransaction(
        id: 'demo-tx-w2-exp-khr',
        accountId: _khrAccountId,
        fromAccount: '444555666',
        toAccount: 'EZE-SUB-88192',
        amount: Money.parse('120000.00', CurrencyCode.khr),
        currency: CurrencyCode.khr,
        type: TransactionType.payment,
        status: TransactionStatus.success,
        counterpartyName: 'អ៊ីនធឺណិត EZECOM (Broadband)',
        counterpartyAccount: 'EZE-SUB-88192',
        reference: 'EZE-77112',
        balanceAfter: Money.parse('3530000.00', CurrencyCode.khr),
        createdAt: DateTime(y, m, 12, 10, 15),
        note: 'Internet broadband subscription',
      ),

      // Week 3 (Days 15 - 21)
      BankTransaction(
        id: 'demo-tx-w3-inc-khr',
        accountId: _khrAccountId,
        fromAccount: '088776655',
        toAccount: '444555666',
        amount: Money.parse('500000.00', CurrencyCode.khr),
        currency: CurrencyCode.khr,
        type: TransactionType.transferIn,
        status: TransactionStatus.success,
        counterpartyName: 'ចាន់ សុខា (Chan Sokha)',
        counterpartyAccount: '088776655',
        reference: 'TRF-SOKHA-01',
        balanceAfter: Money.parse('4030000.00', CurrencyCode.khr),
        createdAt: DateTime(y, m, 17, 13, 0),
        note: 'Reimbursement from colleague',
      ),
      BankTransaction(
        id: 'demo-tx-w3-exp-usd',
        accountId: _usdAccountId,
        fromAccount: '111222333',
        toAccount: 'ZANDO-STORE-04',
        amount: Money.parse('85.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        type: TransactionType.payment,
        status: TransactionStatus.success,
        counterpartyName: 'Zando Store Cambodia',
        counterpartyAccount: 'ZANDO-STORE-04',
        reference: 'ZAN-44129',
        balanceAfter: Money.parse('1005.00', CurrencyCode.usd),
        createdAt: DateTime(y, m, 18, 15, 30),
        note: 'Online store electronics',
      ),

      // Week 4 (Days 22 - 28)
      BankTransaction(
        id: 'demo-tx-w4-inc-usd',
        accountId: _usdAccountId,
        fromAccount: '093221144',
        toAccount: '111222333',
        amount: Money.parse('150.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        type: TransactionType.transferIn,
        status: TransactionStatus.success,
        counterpartyName: 'ប្រាក់កម្រៃប្រឹក្សា (Honorarium)',
        counterpartyAccount: '093221144',
        reference: 'HON-3312',
        balanceAfter: Money.parse('1155.00', CurrencyCode.usd),
        createdAt: DateTime(y, m, 23, 10, 0),
        note: 'Consulting honorarium',
      ),
      BankTransaction(
        id: 'demo-tx-w4-exp-usd',
        accountId: _usdAccountId,
        fromAccount: '111222333',
        toAccount: 'TOTAL-BKK-02',
        amount: Money.parse('55.00', CurrencyCode.usd),
        currency: CurrencyCode.usd,
        type: TransactionType.payment,
        status: TransactionStatus.success,
        counterpartyName: 'TotalEnergies Gas Station',
        counterpartyAccount: 'TOTAL-BKK-02',
        reference: 'TOTAL-772',
        balanceAfter: Money.parse('1100.00', CurrencyCode.usd),
        createdAt: DateTime(y, m, 25, 18, 20),
        note: 'Gasoline & vehicle maintenance',
      ),
      BankTransaction(
        id: 'demo-tx-w4-exp-khr',
        accountId: _khrAccountId,
        fromAccount: '444555666',
        toAccount: 'CHIPMONG-TK-01',
        amount: Money.parse('200000.00', CurrencyCode.khr),
        currency: CurrencyCode.khr,
        type: TransactionType.payment,
        status: TransactionStatus.success,
        counterpartyName: 'ផ្សារទំនើប ជីប ម៉ុង (Chip Mong)',
        counterpartyAccount: 'CHIPMONG-TK-01',
        reference: 'CHIP-9912',
        balanceAfter: Money.parse('3830000.00', CurrencyCode.khr),
        createdAt: DateTime(y, m, 26, 12, 30),
        note: 'Family weekend groceries',
      ),
    ];
  }

  @override
  Stream<String?> authUserIdStream() => _authStream.stream;

  @override
  String? currentUserId() => _profile?.id;

  @override
  Future<UserProfile?> fetchProfile() async => _profile;

  @override
  Future<void> updateProfile({
    required String fullName,
    String? language,
  }) async {
    final current = _profile;
    if (current != null) {
      _profile = current.copyWith(
        fullName: fullName.trim(),
        language: language ?? current.language,
      );
    }
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _resetData(email: email);
    _authStream.add(_userId);
  }

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    _resetData(email: email);
    if (fullName.trim().isNotEmpty) {
      _profile = _profile?.copyWith(fullName: fullName.trim());
    }
    _authStream.add(_userId);
    return const SignUpResult(requiresEmailConfirmation: false);
  }

  @override
  Future<void> setPin(String pin) async {
    _pin = pin;
    _failedPinAttempts = 0;
    _profile = _profile?.copyWith(hasPin: true);
  }

  @override
  Future<bool> verifyPin(String pin) async {
    if (_failedPinAttempts >= 5) {
      throw const AuthFailure(AuthFailureCode.pinLocked);
    }
    if (pin == _pin) {
      _failedPinAttempts = 0;
      return true;
    }
    _failedPinAttempts++;
    return false;
  }

  @override
  Future<void> signOut() async {
    _profile = null;
    _authStream.add(null);
  }

  @override
  Future<List<BankAccount>> fetchAccounts() async => List.unmodifiable(_accounts);

  @override
  Stream<void> watchAccountChanges(String userId) => _accountChanges.stream;

  @override
  Future<BankAccount> openAccount({
    required AccountType type,
    required CurrencyCode currency,
    String? nickname,
  }) async {
    final rng = Random();
    final newNumber = (100000000 + rng.nextInt(900000000)).toString();
    final hasActivePrimary = _accounts.any((a) => a.isPrimary && a.status == AccountStatus.active);
    final isPrimary = !hasActivePrimary;

    final newAcc = BankAccount(
      id: 'demo-acc-${DateTime.now().millisecondsSinceEpoch}',
      userId: _userId,
      accountNo: newNumber,
      accountNumber: newNumber,
      nickname: nickname?.trim().isNotEmpty == true ? nickname!.trim() : null,
      type: type,
      status: AccountStatus.active,
      isPrimary: isPrimary,
      currency: currency,
      balance: Money.parse('0.00', currency),
      createdAt: DateTime.now(),
    );

    _accounts.add(newAcc);
    _directory[newNumber] = RecipientLookup(
      accountNo: newNumber,
      ownerName: _profile?.fullName ?? 'Demo User',
      currency: currency,
    );
    _accountChanges.add(null);
    return newAcc;
  }

  @override
  Future<void> updateNickname({
    required String accountId,
    required String nickname,
  }) async {
    final idx = _accounts.indexWhere((a) => a.id == accountId);
    if (idx == -1) {
      throw const AccountFailure(AccountFailureCode.notFound);
    }
    final trimmed = nickname.trim();
    _accounts[idx] = _accounts[idx].copyWith(
      nickname: trimmed.isEmpty ? null : trimmed,
    );
    _accountChanges.add(null);
  }

  @override
  Future<void> setPrimaryAccount({required String accountId}) async {
    final idx = _accounts.indexWhere((a) => a.id == accountId);
    if (idx == -1) {
      throw const AccountFailure(AccountFailureCode.notFound);
    }
    if (_accounts[idx].status != AccountStatus.active) {
      throw const AccountFailure(AccountFailureCode.notActive);
    }
    for (var i = 0; i < _accounts.length; i++) {
      _accounts[i] = _accounts[i].copyWith(
        isPrimary: _accounts[i].id == accountId,
      );
    }
    _accountChanges.add(null);
  }

  @override
  Future<void> freezeAccount({
    required String accountId,
    required String pin,
  }) async {
    final pinValid = await verifyPin(pin);
    if (!pinValid) {
      throw const AccountFailure(AccountFailureCode.wrongPin);
    }
    final idx = _accounts.indexWhere((a) => a.id == accountId);
    if (idx == -1) {
      throw const AccountFailure(AccountFailureCode.notFound);
    }
    if (_accounts[idx].status != AccountStatus.active) {
      throw const AccountFailure(AccountFailureCode.notActive);
    }
    _accounts[idx] = _accounts[idx].copyWith(status: AccountStatus.frozen);
    _accountChanges.add(null);
  }

  @override
  Future<void> unfreezeAccount({
    required String accountId,
    required String pin,
  }) async {
    final pinValid = await verifyPin(pin);
    if (!pinValid) {
      throw const AccountFailure(AccountFailureCode.wrongPin);
    }
    final idx = _accounts.indexWhere((a) => a.id == accountId);
    if (idx == -1) {
      throw const AccountFailure(AccountFailureCode.notFound);
    }
    if (_accounts[idx].status != AccountStatus.frozen) {
      throw const AccountFailure(AccountFailureCode.notFrozen);
    }
    _accounts[idx] = _accounts[idx].copyWith(status: AccountStatus.active);
    _accountChanges.add(null);
  }

  @override
  Future<void> closeAccount({
    required String accountId,
    required String pin,
  }) async {
    final pinValid = await verifyPin(pin);
    if (!pinValid) {
      throw const AccountFailure(AccountFailureCode.wrongPin);
    }
    final idx = _accounts.indexWhere((a) => a.id == accountId);
    if (idx == -1) {
      throw const AccountFailure(AccountFailureCode.notFound);
    }
    final target = _accounts[idx];
    if (target.status == AccountStatus.closed) {
      throw const AccountFailure(AccountFailureCode.alreadyClosed);
    }
    // Business rule: cannot close if balance > 0
    if (!target.balance.isZero && !target.balance.isNegative) {
      throw const AccountFailure(AccountFailureCode.positiveBalance);
    }

    final wasPrimary = target.isPrimary;
    _accounts[idx] = target.copyWith(
      status: AccountStatus.closed,
      isPrimary: false,
    );

    if (wasPrimary) {
      final nextActiveIdx = _accounts.indexWhere((a) => a.status == AccountStatus.active);
      if (nextActiveIdx != -1) {
        _accounts[nextActiveIdx] = _accounts[nextActiveIdx].copyWith(isPrimary: true);
      }
    }

    _accountChanges.add(null);
  }

  @override
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  }) async {
    return fetchTransactions(
      filter: TransactionFilter(accountId: accountId),
      limit: limit,
      offset: 0,
    );
  }

  @override
  @override
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  }) async {
    final accountId = filter.accountId?.trim();
    final search = filter.searchQuery?.trim().toLowerCase();
    final start = filter.effectiveStartDate;
    final end = filter.effectiveEndDate;

    final filtered = _transactions.where((tx) {
      if (accountId != null && accountId.isNotEmpty) {
        final acc = _accounts
            .where((a) => a.id == accountId || a.accountNo == accountId)
            .firstOrNull;
        final accNo = acc?.accountNo ?? accountId;
        final accId = acc?.id ?? accountId;
        if (tx.accountId != accId &&
            tx.fromAccount != accId &&
            tx.toAccount != accId &&
            tx.fromAccount != accNo &&
            tx.toAccount != accNo &&
            tx.counterpartyAccount != accNo) {
          return false;
        }
      }
      if (filter.currency != null && tx.currency != filter.currency) {
        return false;
      }
      if (filter.type != null && tx.type != filter.type) {
        return false;
      }
      if (filter.status != null && tx.status != filter.status) {
        return false;
      }
      if (start != null && tx.createdAt.isBefore(start)) {
        return false;
      }
      if (end != null && tx.createdAt.isAfter(end)) {
        return false;
      }
      if (filter.minAmountMinor != null &&
          tx.amount.minorUnits < filter.minAmountMinor!) {
        return false;
      }
      if (filter.maxAmountMinor != null &&
          tx.amount.minorUnits > filter.maxAmountMinor!) {
        return false;
      }
      if (search != null && search.isNotEmpty) {
        final matchesNote = tx.note?.toLowerCase().contains(search) ?? false;
        final matchesAmount = tx.amount.toString().contains(search);
        final matchesCounterparty =
            tx.counterpartyName?.toLowerCase().contains(search) ?? false;
        final matchesReference =
            tx.reference?.toLowerCase().contains(search) ?? false;
        final matchesFrom =
            tx.fromAccount?.toLowerCase().contains(search) ?? false;
        final matchesTo =
            tx.toAccount?.toLowerCase().contains(search) ?? false;
        if (!matchesNote &&
            !matchesAmount &&
            !matchesCounterparty &&
            !matchesReference &&
            !matchesFrom &&
            !matchesTo) {
          return false;
        }
      }
      return true;
    }).toList();

    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (offset >= filtered.length) return const [];
    return filtered.skip(offset).take(limit).toList();
  }

  @override
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async {
    final idx = _accounts.indexWhere(
      (a) => a.id == accountId || a.accountNo == accountId,
    );
    if (idx == -1) {
      throw const AccountFailure(AccountFailureCode.notFound);
    }
    final target = _accounts[idx];
    if (target.status != AccountStatus.active) {
      throw const AccountFailure(AccountFailureCode.notActive);
    }

    final newBalance = target.balance + amount;
    final currentAvailable = target.availableBalance ?? target.balance;
    final newAvailable = currentAvailable + amount;
    _accounts[idx] = target.copyWith(
      balance: newBalance,
      availableBalance: newAvailable,
    );

    final isKhqr = note?.contains('KHQR') == true;
    final tx = BankTransaction(
      id: 'DEP-${DateTime.now().millisecondsSinceEpoch}',
      accountId: target.id,
      fromAccount: isKhqr ? 'KHQR-Payer' : null,
      toAccount: target.accountNo,
      amount: amount,
      currency: target.currency,
      type: isKhqr ? TransactionType.transferIn : TransactionType.deposit,
      status: TransactionStatus.success,
      counterpartyName: isKhqr ? 'Sokha Chan (KHQR)' : 'Self Deposit',
      counterpartyAccount: isKhqr ? '098 *** 888' : target.accountNo,
      reference: isKhqr ? 'KHQR-${_txCounter++}' : 'DEP-${_txCounter++}',
      note: note?.trim().isNotEmpty == true
          ? note!.trim()
          : 'Demo funds deposit',
      balanceAfter: newBalance,
      createdAt: DateTime.now(),
    );

    _transactions.insert(0, tx);
    _accountChanges.add(null);
    _transactionChanges.add(null);
    return tx;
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
    final fromIdx = _accounts.indexWhere(
      (a) => a.id == fromAccountId || a.accountNo == fromAccountId,
    );
    if (fromIdx == -1) {
      throw const AccountFailure(AccountFailureCode.notFound);
    }
    final sender = _accounts[fromIdx];
    if (sender.status != AccountStatus.active) {
      throw const AccountFailure(AccountFailureCode.notActive);
    }
    final currentSenderAvailable = sender.availableBalance ?? sender.balance;
    if (currentSenderAvailable.minorUnits < amount.minorUnits) {
      throw const TransferFailure(TransferFailureCode.insufficientFunds);
    }

    final newSenderBalance = sender.balance - amount;
    final newSenderAvailable = currentSenderAvailable - amount;
    _accounts[fromIdx] = sender.copyWith(
      balance: newSenderBalance,
      availableBalance: newSenderAvailable,
    );

    final cleanTo = toAccount.replaceAll(RegExp(r'\s+'), '');
    final toIdx = _accounts.indexWhere(
      (a) => a.accountNo == cleanTo || a.id == cleanTo,
    );
    if (toIdx != -1) {
      final recipient = _accounts[toIdx];
      final currentRecipientAvailable =
          recipient.availableBalance ?? recipient.balance;
      _accounts[toIdx] = recipient.copyWith(
        balance: recipient.balance + amount,
        availableBalance: currentRecipientAvailable + amount,
      );
    }

    final effectiveRef = reference?.trim().isNotEmpty == true
        ? reference!.trim()
        : 'TRF-${_txCounter++}';

    final effectiveCounterparty = counterpartyName?.trim().isNotEmpty == true
        ? counterpartyName!.trim()
        : (toIdx != -1
            ? (_accounts[toIdx].nickname ?? 'Internal Account')
            : (_directory[cleanTo]?.ownerName ?? 'Transfer to $cleanTo'));

    final tx = BankTransaction(
      id: 'TX-${DateTime.now().millisecondsSinceEpoch}-${_txCounter++}',
      accountId: sender.id,
      fromAccount: sender.accountNo,
      toAccount: cleanTo,
      amount: amount,
      currency: sender.currency,
      type: TransactionType.transferOut,
      status: TransactionStatus.success,
      counterpartyName: effectiveCounterparty,
      counterpartyAccount: cleanTo,
      reference: effectiveRef,
      note: note?.trim().isNotEmpty == true ? note!.trim() : 'Demo transfer',
      balanceAfter: newSenderBalance,
      createdAt: DateTime.now(),
    );

    _transactions.insert(0, tx);

    if (toIdx != -1) {
      final recipient = _accounts[toIdx];
      final rxTx = BankTransaction(
        id: 'TX-RX-${DateTime.now().millisecondsSinceEpoch}-${_txCounter++}',
        accountId: recipient.id,
        fromAccount: sender.accountNo,
        toAccount: recipient.accountNo,
        amount: amount,
        currency: recipient.currency,
        type: TransactionType.transferIn,
        status: TransactionStatus.success,
        counterpartyName: sender.nickname ?? 'Main Account',
        counterpartyAccount: sender.accountNo,
        reference: effectiveRef,
        note: note?.trim().isNotEmpty == true
            ? note!.trim()
            : 'Received transfer',
        balanceAfter: recipient.balance,
        createdAt: DateTime.now(),
      );
      _transactions.insert(1, rxTx);
    }

    _accountChanges.add(null);
    _transactionChanges.add(null);
    return tx;
  }

  @override
  Stream<void> watchTransactionChanges() => _transactionChanges.stream;

  @override
  Future<RecipientLookup?> lookupAccount(String accountNo) async {
    final clean = accountNo.replaceAll(RegExp(r'\s+'), '');
    if (_directory.containsKey(clean)) {
      return _directory[clean];
    }
    if (RegExp(r'^\d{8,10}$').hasMatch(clean)) {
      final isKhr = clean.startsWith('4') || clean.startsWith('6') || clean.startsWith('7');
      final synth = RecipientLookup(
        accountNo: clean,
        ownerName: 'អ្នកទទួល ($clean)',
        currency: isKhr ? CurrencyCode.khr : CurrencyCode.usd,
      );
      _directory[clean] = synth;
      return synth;
    }
    return null;
  }

  @override
  Future<String> transferFunds({
    required String fromAccountId,
    required String toAccountNo,
    required Money amount,
    required String pin,
    String? note,
    String transactionType = 'transfer',
  }) async {
    if (_failedPinAttempts >= 5) {
      throw const TransferFailure(TransferFailureCode.pinLocked);
    }
    if (pin != _pin) {
      _failedPinAttempts++;
      throw const TransferFailure(TransferFailureCode.invalidPin);
    }
    _failedPinAttempts = 0;

    if (amount.minorUnits <= BigInt.zero) {
      throw const TransferFailure(TransferFailureCode.invalidAmount);
    }

    final fromIndex = _accounts.indexWhere((a) => a.id == fromAccountId);
    if (fromIndex == -1) {
      throw const TransferFailure(TransferFailureCode.accountNotFound);
    }
    final fromAccount = _accounts[fromIndex];
    final cleanTo = toAccountNo.replaceAll(RegExp(r'\s+'), '');
    var recipient = _directory[cleanTo];
    if (recipient == null && RegExp(r'^\d{8,10}$').hasMatch(cleanTo)) {
      recipient = RecipientLookup(
        accountNo: cleanTo,
        ownerName: 'អ្នកទទួល ($cleanTo)',
        currency: fromAccount.currency,
      );
      _directory[cleanTo] = recipient;
    }
    if (recipient == null) {
      throw const TransferFailure(TransferFailureCode.accountNotFound);
    }
    if (recipient.accountNo == fromAccount.accountNo) {
      throw const TransferFailure(TransferFailureCode.sameAccount);
    }
    if (recipient.currency != fromAccount.currency) {
      if (recipient.ownerName.startsWith('អ្នកទទួល')) {
        recipient = RecipientLookup(
          accountNo: cleanTo,
          ownerName: recipient.ownerName,
          currency: fromAccount.currency,
        );
        _directory[cleanTo] = recipient;
      } else {
        throw const TransferFailure(TransferFailureCode.currencyMismatch);
      }
    }
    if (fromAccount.effectiveAvailableBalance.minorUnits < amount.minorUnits) {
      throw const TransferFailure(TransferFailureCode.insufficientFunds);
    }

    final updatedFrom = BankAccount(
      id: fromAccount.id,
      userId: fromAccount.userId,
      accountNo: fromAccount.accountNo,
      currency: fromAccount.currency,
      balance: Money.fromMinorUnits(
        fromAccount.balance.minorUnits - amount.minorUnits,
        fromAccount.currency,
      ),
      availableBalance: Money.fromMinorUnits(
        fromAccount.effectiveAvailableBalance.minorUnits - amount.minorUnits,
        fromAccount.currency,
      ),
      nickname: fromAccount.nickname,
      type: fromAccount.type,
      status: fromAccount.status,
      createdAt: fromAccount.createdAt,
    );
    _accounts = [
      for (var i = 0; i < _accounts.length; i++)
        i == fromIndex ? updatedFrom : _accounts[i],
    ];

    // If destination account is an account owned by user or in bank, credit it
    final toIndex = _accounts.indexWhere((a) => a.accountNo == cleanTo);
    if (toIndex != -1) {
      final toAccount = _accounts[toIndex];
      final updatedTo = BankAccount(
        id: toAccount.id,
        userId: toAccount.userId,
        accountNo: toAccount.accountNo,
        currency: toAccount.currency,
        balance: Money.fromMinorUnits(
          toAccount.balance.minorUnits + amount.minorUnits,
          toAccount.currency,
        ),
        availableBalance: Money.fromMinorUnits(
          toAccount.effectiveAvailableBalance.minorUnits + amount.minorUnits,
          toAccount.currency,
        ),
        nickname: toAccount.nickname,
        type: toAccount.type,
        status: toAccount.status,
        createdAt: toAccount.createdAt,
      );
      _accounts = [
        for (var i = 0; i < _accounts.length; i++)
          i == toIndex ? updatedTo : _accounts[i],
      ];
    }

    final txId = 'DEMO-${DateTime.now().millisecondsSinceEpoch}-${_txCounter++}';
    _transactions = [
      BankTransaction(
        id: txId,
        accountId: fromAccount.id,
        fromAccount: fromAccount.accountNo,
        toAccount: cleanTo,
        amount: amount,
        currency: fromAccount.currency,
        type: TransactionType.fromRaw(transactionType),
        status: TransactionStatus.success,
        counterpartyName: _directory[cleanTo]?.ownerName ?? 'Transfer to $cleanTo',
        counterpartyAccount: cleanTo,
        reference: txId,
        note: note?.trim().isEmpty == true ? null : note?.trim(),
        balanceAfter: updatedFrom.balance,
        createdAt: DateTime.now(),
      ),
      ..._transactions,
    ];

    _accountChanges.add(null);
    _transactionChanges.add(null);
    return txId;
  }

  @override
  Future<List<SavedContact>> fetchContacts() async =>
      List.unmodifiable(_contacts);

  @override
  Future<SavedContact> addContact({
    required String contactName,
    required String accountNo,
  }) async {
    final clean = accountNo.replaceAll(RegExp(r'\s+'), '');
    final existingIdx = _contacts.indexWhere((c) => c.accountNo == clean);
    final saved = SavedContact(
      id: existingIdx >= 0
          ? _contacts[existingIdx].id
          : 'demo-contact-${_contacts.length + 1}',
      userId: _userId,
      contactName: contactName.trim(),
      accountNo: clean,
      createdAt: DateTime.now(),
    );
    if (existingIdx >= 0) {
      _contacts[existingIdx] = saved;
    } else {
      _contacts = [..._contacts, saved]
        ..sort((a, b) => a.contactName.compareTo(b.contactName));
    }
    return saved;
  }

  @override
  Future<void> deleteContact(String contactId) async {
    _contacts = _contacts.where((c) => c.id != contactId).toList();
  }

  @override
  Future<RecipientLookup?> lookupPartnerAccount({
    required String bankCode,
    required String accountNo,
    CurrencyCode? currency,
  }) async {
    final clean = accountNo.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^\d{8,10}$').hasMatch(clean)) return null;
    final upperBank = bankCode.trim().toUpperCase();
    return RecipientLookup(
      accountNo: clean,
      ownerName: '$upperBank Customer ($clean)',
      currency: currency ?? CurrencyCode.usd,
      bankCode: upperBank,
      bankName: upperBank == 'MYBANK' ? 'My Bank' : upperBank,
    );
  }

  @override
  Future<String> transferInterbank({
    required String fromAccountId,
    required String toBankCode,
    required String toAccountNo,
    required String toName,
    required Money amount,
    required String pin,
    String? note,
  }) async {
    return transferFunds(
      fromAccountId: fromAccountId,
      toAccountNo: toAccountNo,
      amount: amount,
      pin: pin,
      note: note ?? 'Interbank to ${toBankCode.toUpperCase()}',
    );
  }

  @override
  Future<String> transferInternal({
    required String fromAccountId,
    required String toAccountNo,
    required Money amount,
    required String pin,
    required String idempotencyKey,
    String? note,
  }) async {
    // 1. Idempotency check
    if (_idempotencyRecord.containsKey(idempotencyKey)) {
      return _idempotencyRecord[idempotencyKey]!;
    }

    // 2. PIN verification
    if (_failedPinAttempts >= 5) {
      throw const TransferFailure(TransferFailureCode.pinLocked);
    }
    if (pin != _pin) {
      _failedPinAttempts++;
      if (_failedPinAttempts >= 5) {
        throw const TransferFailure(TransferFailureCode.pinLocked);
      }
      throw const TransferFailure(TransferFailureCode.invalidPin);
    }
    _failedPinAttempts = 0;

    // 3. Amount check
    if (amount.minorUnits <= BigInt.zero) {
      throw const TransferFailure(TransferFailureCode.invalidAmount);
    }

    // 4. Source account check
    final fromIndex = _accounts.indexWhere((a) => a.id == fromAccountId);
    if (fromIndex == -1) {
      throw const TransferFailure(TransferFailureCode.accountNotFound);
    }
    final fromAccount = _accounts[fromIndex];
    if (fromAccount.status != AccountStatus.active) {
      throw const TransferFailure(TransferFailureCode.accountFrozen);
    }

    // 5. Limits check
    final limits = await fetchTransferLimits(fromAccount.currency);
    if (amount.minorUnits > limits.perTransactionLimit.minorUnits) {
      throw const TransferFailure(TransferFailureCode.perTransactionLimitExceeded);
    }
    if (limits.usedToday.minorUnits + amount.minorUnits > limits.dailyLimit.minorUnits) {
      throw const TransferFailure(TransferFailureCode.dailyLimitExceeded);
    }

    // 6. Recipient check
    final cleanTo = toAccountNo.replaceAll(RegExp(r'\s+'), '');
    var recipient = _directory[cleanTo];
    if (recipient == null && RegExp(r'^\d{8,10}$').hasMatch(cleanTo)) {
      recipient = RecipientLookup(
        accountNo: cleanTo,
        ownerName: 'អ្នកទទួល ($cleanTo)',
        currency: fromAccount.currency,
      );
      _directory[cleanTo] = recipient;
    }
    if (recipient == null) {
      throw const TransferFailure(TransferFailureCode.accountNotFound);
    }
    if (recipient.accountNo == fromAccount.accountNo) {
      throw const TransferFailure(TransferFailureCode.sameAccount);
    }
    if (recipient.currency != fromAccount.currency) {
      throw const TransferFailure(TransferFailureCode.currencyMismatch);
    }

    // 7. Balance check
    if (fromAccount.effectiveAvailableBalance.minorUnits < amount.minorUnits) {
      throw const TransferFailure(TransferFailureCode.insufficientFunds);
    }

    // 8. Debit source
    final updatedFrom = fromAccount.copyWith(
      balance: Money.fromMinorUnits(
        fromAccount.balance.minorUnits - amount.minorUnits,
        fromAccount.currency,
      ),
      availableBalance: Money.fromMinorUnits(
        fromAccount.effectiveAvailableBalance.minorUnits - amount.minorUnits,
        fromAccount.currency,
      ),
    );
    _accounts = [
      for (var i = 0; i < _accounts.length; i++)
        i == fromIndex ? updatedFrom : _accounts[i],
    ];

    // 9. Credit destination if internal
    BankAccount? updatedToAccount;
    final toIndex = _accounts.indexWhere((a) => a.accountNo == cleanTo);
    if (toIndex != -1) {
      final toAccount = _accounts[toIndex];
      final updatedTo = toAccount.copyWith(
        balance: Money.fromMinorUnits(
          toAccount.balance.minorUnits + amount.minorUnits,
          toAccount.currency,
        ),
        availableBalance: Money.fromMinorUnits(
          toAccount.effectiveAvailableBalance.minorUnits + amount.minorUnits,
          toAccount.currency,
        ),
      );
      updatedToAccount = updatedTo;
      _accounts = [
        for (var i = 0; i < _accounts.length; i++)
          i == toIndex ? updatedTo : _accounts[i],
      ];
    }

    // 10. Accumulate limits
    if (fromAccount.currency == CurrencyCode.usd) {
      _usedTodayUsdMinor += amount.minorUnits;
    } else {
      _usedTodayKhrMinor += amount.minorUnits;
    }

    // 11. Transaction record(s)
    final now = DateTime.now();
    final txId = 'DEMO-TX-${now.millisecondsSinceEpoch}-${++_txCounter}';
    final cleanNote = note?.trim().isEmpty == true ? null : note?.trim();
    _transactions = [
      if (updatedToAccount != null)
        BankTransaction(
          id: '$txId-in',
          accountId: updatedToAccount.id,
          fromAccount: fromAccount.accountNo,
          toAccount: cleanTo,
          amount: amount,
          currency: fromAccount.currency,
          type: TransactionType.transferIn,
          status: TransactionStatus.success,
          counterpartyName: fromAccount.nickname ?? fromAccount.formattedAccountNo,
          counterpartyAccount: fromAccount.accountNo,
          reference: txId,
          note: cleanNote,
          balanceAfter: updatedToAccount.balance,
          createdAt: now,
        ),
      BankTransaction(
        id: txId,
        accountId: fromAccount.id,
        fromAccount: fromAccount.accountNo,
        toAccount: cleanTo,
        amount: amount,
        currency: fromAccount.currency,
        type: TransactionType.transferOut,
        status: TransactionStatus.success,
        counterpartyName: recipient.ownerName,
        counterpartyAccount: cleanTo,
        reference: txId,
        note: cleanNote,
        balanceAfter: updatedFrom.balance,
        createdAt: now,
      ),
      ..._transactions,
    ];

    _idempotencyRecord[idempotencyKey] = txId;
    _accountChanges.add(null);
    _transactionChanges.add(null);
    return txId;
  }

  @override
  Future<List<SavedRecipient>> fetchSavedRecipients() async {
    return List.unmodifiable(_savedRecipients);
  }

  @override
  Future<SavedRecipient> saveRecipient({
    required RecipientType type,
    String? bankCode,
    required String accountNumber,
    required String accountName,
    String? nickname,
    bool isFavorite = false,
  }) async {
    final clean = accountNumber.replaceAll(RegExp(r'\s+'), '');
    final existingIdx = _savedRecipients.indexWhere(
      (r) => r.accountNumber == clean && (bankCode == null || r.bankCode == bankCode),
    );
    final item = SavedRecipient(
      id: existingIdx >= 0 ? _savedRecipients[existingIdx].id : 'demo-rec-${_savedRecipients.length + 1}',
      userId: _userId,
      type: type,
      bankCode: bankCode,
      accountNumber: clean,
      accountName: accountName.trim(),
      nickname: nickname?.trim().isEmpty == true ? null : nickname?.trim(),
      isFavorite: isFavorite,
      createdAt: DateTime.now(),
    );
    if (existingIdx >= 0) {
      _savedRecipients[existingIdx] = item;
    } else {
      _savedRecipients = [item, ..._savedRecipients];
    }
    return item;
  }

  @override
  Future<void> updateRecipient({
    required String id,
    String? nickname,
    bool? isFavorite,
  }) async {
    final idx = _savedRecipients.indexWhere((r) => r.id == id);
    if (idx >= 0) {
      final current = _savedRecipients[idx];
      _savedRecipients[idx] = current.copyWith(
        nickname: nickname ?? current.nickname,
        isFavorite: isFavorite ?? current.isFavorite,
      );
    }
  }

  @override
  Future<void> deleteRecipient(String recipientId) async {
    _savedRecipients = _savedRecipients.where((r) => r.id != recipientId).toList();
  }

  @override
  Future<TransferLimit> fetchTransferLimits(CurrencyCode currency) async {
    if (currency == CurrencyCode.usd) {
      return TransferLimit(
        userId: _userId,
        currency: CurrencyCode.usd,
        dailyLimit: Money.parse('50000.00', CurrencyCode.usd),
        perTransactionLimit: Money.parse('10000.00', CurrencyCode.usd),
        usedToday: Money.fromMinorUnits(_usedTodayUsdMinor, CurrencyCode.usd),
      );
    } else {
      return TransferLimit(
        userId: _userId,
        currency: CurrencyCode.khr,
        dailyLimit: Money.parse('200000000.00', CurrencyCode.khr),
        perTransactionLimit: Money.parse('40000000.00', CurrencyCode.khr),
        usedToday: Money.fromMinorUnits(_usedTodayKhrMinor, CurrencyCode.khr),
      );
    }
  }

  @override
  Future<List<SavedRecipient>> fetchRecentRecipients() async {
    final recents = <SavedRecipient>[];
    final seen = <String>{};
    for (final tx in _transactions) {
      if (tx.type == TransactionType.transferOut || tx.type == TransactionType.transfer) {
        final to = tx.toAccount;
        if (to != null && !seen.contains(to)) {
          seen.add(to);
          final savedMatch = _savedRecipients.where((r) => r.accountNumber == to).firstOrNull;
          if (savedMatch != null) {
            recents.add(savedMatch);
          } else {
            recents.add(
              SavedRecipient(
                id: 'recent-${tx.id}',
                userId: _userId,
                type: RecipientType.internal,
                accountNumber: to,
                accountName: tx.counterpartyName ?? to,
                createdAt: tx.createdAt,
              ),
            );
          }
        }
      }
    }
    return recents.take(5).toList();
  }

  @override
  Future<void> approveQrSession(String token) async {
    if (token.trim().isEmpty) {
      throw const QrLoginFailure(QrLoginFailureCode.notFound);
    }
  }

  @override
  Future<PaymentReceipt> executePayment({
    required String fromAccountId,
    required Money amount,
    required String type,
    required String biller,
    required String reference,
    required String pin,
  }) async {
    if (pin != _pin) {
      _failedPinAttempts++;
      if (_failedPinAttempts >= 5) {
        throw const TransferFailure(TransferFailureCode.pinLocked);
      }
      throw const TransferFailure(TransferFailureCode.invalidPin);
    }
    _failedPinAttempts = 0;

    final fromIdx = _accounts.indexWhere((a) => a.id == fromAccountId);
    if (fromIdx < 0) {
      throw const TransferFailure(TransferFailureCode.accountNotFound);
    }
    final fromAccount = _accounts[fromIdx];
    if (fromAccount.balance.minorUnits < amount.minorUnits) {
      throw const TransferFailure(TransferFailureCode.insufficientFunds);
    }

    final currentAvailable = fromAccount.availableBalance ?? fromAccount.balance;
    final newBalance = Money.fromMinorUnits(
      fromAccount.balance.minorUnits - amount.minorUnits,
      fromAccount.currency,
    );
    final newAvailable = Money.fromMinorUnits(
      currentAvailable.minorUnits - amount.minorUnits,
      fromAccount.currency,
    );
    final updatedFrom = fromAccount.copyWith(
      balance: newBalance,
      availableBalance: newAvailable,
    );
    _accounts = [
      for (var i = 0; i < _accounts.length; i++)
        i == fromIdx ? updatedFrom : _accounts[i],
    ];

    final txId = 'demo-tx-${++_txCounter}';
    final now = DateTime.now();

    _transactions = [
      BankTransaction(
        id: txId,
        accountId: fromAccount.id,
        fromAccount: fromAccount.accountNo,
        toAccount: reference,
        amount: amount,
        currency: fromAccount.currency,
        type: TransactionType.payment,
        status: TransactionStatus.success,
        counterpartyName: biller,
        counterpartyAccount: reference,
        reference: txId,
        note: type == 'top_up'
            ? 'បញ្ចូលលុយទូរស័ព្ទ ($biller)'
            : 'បង់វិក្កយបត្រ ($biller)',
        balanceAfter: newBalance,
        createdAt: now,
      ),
      ..._transactions,
    ];

    _accountChanges.add(null);
    _transactionChanges.add(null);

    return PaymentReceipt(
      transactionId: txId,
      billerName: biller,
      reference: reference,
      amount: amount,
      timestamp: now,
      isTopUp: type == 'top_up',
    );
  }
}

final demoSandboxProvider = Provider<DemoSandboxRepository>((ref) {
  return DemoSandboxRepository();
});

class DemoSandboxActiveNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setActive(bool value) {
    state = value;
  }
}

final demoSandboxActiveProvider =
    NotifierProvider<DemoSandboxActiveNotifier, bool>(
  DemoSandboxActiveNotifier.new,
);

