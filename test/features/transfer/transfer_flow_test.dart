import 'dart:async';

import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/data/biometric_service.dart';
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
import 'package:demo_bank_app/features/transfer/domain/recipient_lookup.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_contact.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_recipient.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_limit.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_receipt.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_repository.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_providers.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_receipt_screen.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_review_screen.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_screen.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _SignedInAuthController extends AuthController {
  @override
  Future<AuthStateSnapshot> build() async {
    return AuthStateSnapshot(
      status: AuthFlowStatus.authenticated,
      profile: UserProfile(
        id: 'u1',
        fullName: 'Sokha Sender',
        hasPin: true,
        createdAt: DateTime(2026),
      ),
    );
  }
}

class _FakeSecureStorage implements SecureStorageService {
  final Map<String, String> _store = {};

  @override
  Future<void> delete(String key) async => _store.remove(key);

  @override
  Future<bool> isBiometricEnabled() async => false;

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> setBiometricEnabled(bool enabled) async {}

  @override
  Future<void> write(String key, String value) async => _store[key] = value;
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
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {}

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

class _FakeAccountRepository implements AccountRepository {
  _FakeAccountRepository(this.accounts);

  List<BankAccount> accounts;
  final _changes = StreamController<void>.broadcast();

  @override
  Future<List<BankAccount>> fetchAccounts() async => accounts;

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

class _FakeTransferRepository implements TransferRepository {
  _FakeTransferRepository({
    required this.directory,
    List<SavedContact>? contacts,
    required this.accountRepo,
  }) : contacts = List.of(contacts ?? const []);

  final Map<String, RecipientLookup> directory;
  final List<SavedContact> contacts;
  final _FakeAccountRepository accountRepo;

  bool throwContactsError = false;
  TransferFailureCode? nextTransferFailure;
  int transferCalls = 0;

  @override
  Future<RecipientLookup?> lookupAccount(String accountNo) async {
    return directory[accountNo];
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
    transferCalls++;
    if (nextTransferFailure != null) {
      throw TransferFailure(nextTransferFailure!);
    }
    if (pin != '123456') {
      throw const TransferFailure(TransferFailureCode.invalidPin);
    }

    final idx = accountRepo.accounts.indexWhere((a) => a.id == fromAccountId);
    if (idx == -1) {
      throw const TransferFailure(TransferFailureCode.accountNotFound);
    }
    final from = accountRepo.accounts[idx];
    if (from.balance.minorUnits < amount.minorUnits) {
      throw const TransferFailure(TransferFailureCode.insufficientFunds);
    }

    accountRepo.accounts = [
      for (final a in accountRepo.accounts)
        if (a.id == fromAccountId)
          BankAccount(
            id: a.id,
            userId: a.userId,
            accountNo: a.accountNo,
            currency: a.currency,
            balance: Money.fromMinorUnits(
              a.balance.minorUnits - amount.minorUnits,
              a.currency,
            ),
            createdAt: a.createdAt,
          )
        else
          a,
    ];
    return 'tx-uuid-999';
  }

  @override
  Future<List<SavedContact>> fetchContacts() async {
    if (throwContactsError) {
      throw const TransferFailure(TransferFailureCode.network);
    }
    return List.unmodifiable(contacts);
  }

  @override
  Future<SavedContact> addContact({
    required String contactName,
    required String accountNo,
  }) async {
    final clean = accountNo.replaceAll(RegExp(r'\s+'), '');
    final existingIdx = contacts.indexWhere((c) => c.accountNo == clean);
    final saved = SavedContact(
      id: existingIdx >= 0 ? contacts[existingIdx].id : 'c-${contacts.length + 1}',
      userId: 'u1',
      contactName: contactName.trim(),
      accountNo: clean,
      createdAt: DateTime(2026),
    );
    if (existingIdx >= 0) {
      contacts[existingIdx] = saved;
    } else {
      contacts.add(saved);
    }
    return saved;
  }

  @override
  Future<void> deleteContact(String contactId) async {
    contacts.removeWhere((c) => c.id == contactId);
  }

  @override
  Future<RecipientLookup?> lookupPartnerAccount({
    required String bankCode,
    required String accountNo,
    CurrencyCode? currency,
  }) async =>
      lookupAccount(accountNo);

  @override
  Future<String> transferInterbank({
    required String fromAccountId,
    required String toBankCode,
    required String toAccountNo,
    required String toName,
    required Money amount,
    required String pin,
    String? note,
  }) async =>
      transferFunds(
        fromAccountId: fromAccountId,
        toAccountNo: toAccountNo,
        amount: amount,
        pin: pin,
        note: note,
      );

  @override
  Future<String> transferInternal({
    required String fromAccountId,
    required String toAccountNo,
    required Money amount,
    required String pin,
    required String idempotencyKey,
    String? note,
  }) async {
    return transferFunds(
      fromAccountId: fromAccountId,
      toAccountNo: toAccountNo,
      amount: amount,
      pin: pin,
      note: note,
    );
  }

  @override
  Future<List<SavedRecipient>> fetchSavedRecipients() async => const [];

  @override
  Future<SavedRecipient> saveRecipient({
    required RecipientType type,
    String? bankCode,
    required String accountNumber,
    required String accountName,
    String? nickname,
    bool isFavorite = false,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> updateRecipient({
    required String id,
    String? nickname,
    bool? isFavorite,
  }) async {}

  @override
  Future<void> deleteRecipient(String recipientId) async {}

  @override
  Future<TransferLimit> fetchTransferLimits(CurrencyCode currency) async {
    return TransferLimit.defaultLimit(currency);
  }

  @override
  Future<List<SavedRecipient>> fetchRecentRecipients() async => const [];
}

Widget _buildApp({
  required _FakeAccountRepository accountRepo,
  required _FakeTransferRepository transferRepo,
  String initialLocation = AppRoutes.transfer,
}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: AppRoutes.transfer,
        builder: (context, state) => const TransferScreen(),
      ),
      GoRoute(
        path: AppRoutes.transferReview,
        builder: (context, state) =>
            TransferReviewScreen(args: state.extra! as TransferReviewArgs),
      ),
      GoRoute(
        path: AppRoutes.transferReceipt,
        builder: (context, state) => TransferReceiptScreen(
          receipt: state.extra! as TransferReceipt,
        ),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
      authControllerProvider.overrideWith(_SignedInAuthController.new),
      secureStorageProvider.overrideWithValue(_FakeSecureStorage()),
      biometricServiceProvider.overrideWithValue(_FakeBiometricService()),
      accountRepositoryProvider.overrideWithValue(accountRepo),
      transactionRepositoryProvider.overrideWithValue(_FakeTransactionRepository()),
      transferRepositoryProvider.overrideWithValue(transferRepo),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    ),
  );
}

void main() {
  final usdAccount = BankAccount(
    id: 'acc-usd',
    userId: 'u1',
    accountNo: '111111111',
    currency: CurrencyCode.usd,
    balance: Money.parse('1000.00', CurrencyCode.usd),
    createdAt: DateTime(2026),
  );
  final khrAccount = BankAccount(
    id: 'acc-khr',
    userId: 'u1',
    accountNo: '222222222',
    currency: CurrencyCode.khr,
    balance: Money.parse('4000000.00', CurrencyCode.khr),
    createdAt: DateTime(2026),
  );

  Map<String, RecipientLookup> buildDirectory() => {
        '111111111': const RecipientLookup(
          accountNo: '111111111',
          ownerName: 'Sokha Sender',
          currency: CurrencyCode.usd,
        ),
        '333333333': const RecipientLookup(
          accountNo: '333333333',
          ownerName: 'Dara Receiver',
          currency: CurrencyCode.usd,
        ),
        '444444444': const RecipientLookup(
          accountNo: '444444444',
          ownerName: 'Khmeng KHR',
          currency: CurrencyCode.khr,
        ),
      };

  testWidgets(
    'Lookup validation covers not found, same account, currency mismatch, and happy path to receipt',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final accountRepo = _FakeAccountRepository([usdAccount, khrAccount]);
      final transferRepo = _FakeTransferRepository(
        directory: buildDirectory(),
        accountRepo: accountRepo,
      );

      await tester.pumpWidget(
        _buildApp(accountRepo: accountRepo, transferRepo: transferRepo),
      );
      await tester.pumpAndSettle();

      // Empty contacts state initially.
      expect(find.text('No saved contacts yet.'), findsOneWidget);

      final accountField = find.byType(TextFormField).first;

      // 1) Unknown account -> ACCOUNT_NOT_FOUND message.
      await tester.enterText(accountField, '999999999');
      await tester.pumpAndSettle();
      expect(
        find.text('Account not found. Check the 9-digit number.'),
        findsOneWidget,
      );

      // 2) Same account -> same account error.
      await tester.enterText(accountField, '111111111');
      await tester.pumpAndSettle();
      expect(
        find.text('Cannot transfer to the same account.'),
        findsOneWidget,
      );

      // 3) KHR recipient while USD sender is active -> currency mismatch error.
      await tester.enterText(accountField, '444444444');
      await tester.pumpAndSettle();
      expect(
        find.text('Currency mismatch: recipient account is KHR.'),
        findsOneWidget,
      );

      // 4) Valid USD recipient -> Verified Recipient card shown.
      await tester.enterText(accountField, '333333333');
      await tester.pumpAndSettle();
      expect(find.text('Dara Receiver'), findsOneWidget);
      expect(find.textContaining('Verified Recipient'), findsOneWidget);

      // Enter amount and note.
      final amountField = find.byType(TextFormField).at(1);
      final noteField = find.byType(TextFormField).at(2);
      await tester.enterText(amountField, '25.50');
      await tester.enterText(noteField, 'Lunch');
      await tester.pumpAndSettle();

      // Review Transfer -> navigate to ReviewScreen.
      final reviewBtn = find.text('Review Transfer');
      await tester.ensureVisible(reviewBtn);
      await tester.tap(reviewBtn);
      await tester.pumpAndSettle();

      expect(find.text('Confirm Transfer'), findsOneWidget);
      expect(find.text(r'$25.50'), findsOneWidget);
      expect(find.text('Lunch'), findsOneWidget);

      // Confirm & Send -> open PIN sheet.
      await tester.tap(find.text('Confirm & Send'));
      await tester.pumpAndSettle();
      expect(find.text('Authorize Transfer'), findsOneWidget);

      // Enter 6-digit PIN: 123456.
      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      // Receipt screen shown with updated reference ID.
      expect(find.text('Transfer Successful'), findsAtLeastNWidgets(1));
      expect(find.text('tx-uuid-999'), findsOneWidget);
      expect(find.text('Dara Receiver'), findsOneWidget);
      expect(find.text(r'$25.50'), findsOneWidget);
      expect(transferRepo.transferCalls, 1);

      // Done returns to Dashboard with updated balance (974.50 USD).
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('974.50 USD'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets(
    'Handles INVALID_PIN inside sheet and INSUFFICIENT_FUNDS on review screen',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final accountRepo = _FakeAccountRepository([usdAccount]);
      final transferRepo = _FakeTransferRepository(
        directory: buildDirectory(),
        accountRepo: accountRepo,
      );

      await tester.pumpWidget(
        _buildApp(accountRepo: accountRepo, transferRepo: transferRepo),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '333333333');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(1), '1500.00');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Review Transfer'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Send'));
      await tester.pumpAndSettle();

      // First try wrong PIN -> stays in sheet and displays error.
      transferRepo.nextTransferFailure = TransferFailureCode.invalidPin;
      for (final d in ['0', '0', '0', '0', '0', '0']) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Incorrect PIN. Transfer was cancelled.'), findsOneWidget);
      expect(find.text('Authorize Transfer'), findsOneWidget);

      // Next simulate valid PIN reaching server insufficient funds check.
      transferRepo.nextTransferFailure = null;
      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(
        find.text('Insufficient balance in selected account.'),
        findsOneWidget,
      );
      expect(find.text('Confirm & Send'), findsOneWidget);
    },
  );

  testWidgets(
    'Saved contacts can be added, selected to populate recipient, and deleted',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final accountRepo = _FakeAccountRepository([usdAccount]);
      final transferRepo = _FakeTransferRepository(
        directory: buildDirectory(),
        accountRepo: accountRepo,
      );

      await tester.pumpWidget(
        _buildApp(accountRepo: accountRepo, transferRepo: transferRepo),
      );
      await tester.pumpAndSettle();

      // Open Add Contact dialog.
      await tester.tap(find.text('Add Contact'));
      await tester.pumpAndSettle();

      final dialogFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(dialogFields.at(0), 'Dara');
      await tester.enterText(dialogFields.at(1), '333333333');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Contact saved'), findsOneWidget);
      expect(find.text('Dara (333 333 333)'), findsOneWidget);

      // Select contact -> auto-verifies Dara Receiver.
      await tester.tap(find.text('Dara (333 333 333)'));
      await tester.pumpAndSettle();
      expect(find.text('Dara Receiver'), findsOneWidget);

      // Delete contact via chip delete button.
      await tester.tap(find.byTooltip('Delete contact'));
      await tester.pumpAndSettle();
      expect(find.text('Dara (333 333 333)'), findsNothing);
      expect(find.text('No saved contacts yet.'), findsOneWidget);
    },
  );
}

