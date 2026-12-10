import 'dart:async';

import 'package:demo_bank_app/core/router/app_router.dart';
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
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_screen.dart';
import 'package:demo_bank_app/features/khqr/domain/khqr_codec.dart';
import 'package:demo_bank_app/features/khqr/presentation/qr_pay_confirm_screen.dart';
import 'package:demo_bank_app/features/khqr/presentation/receive_qr_screen.dart';
import 'package:demo_bank_app/features/khqr/presentation/scan_qr_screen.dart';
import 'package:demo_bank_app/features/transfer/domain/recipient_lookup.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_contact.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_recipient.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_limit.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_receipt.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_repository.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_providers.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_receipt_screen.dart';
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
    required this.accountRepo,
  });

  final Map<String, RecipientLookup> directory;
  final _FakeAccountRepository accountRepo;

  String? lastTransactionType;
  Money? lastAmount;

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
    if (pin != '123456') {
      throw const TransferFailure(TransferFailureCode.invalidPin);
    }
    lastTransactionType = transactionType;
    lastAmount = amount;

    final idx = accountRepo.accounts.indexWhere((a) => a.id == fromAccountId);
    if (idx == -1) {
      throw const TransferFailure(TransferFailureCode.accountNotFound);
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
    return 'qr-tx-100';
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

  @override
  Future<List<SavedContact>> fetchContacts() async => const [];

  @override
  Future<SavedContact> addContact({
    required String contactName,
    required String accountNo,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteContact(String contactId) async {}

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
        transactionType: 'qr_payment',
      );
}

Widget _buildTestRouter({
  required _FakeAccountRepository accountRepo,
  required _FakeTransferRepository transferRepo,
  required String initialLocation,
  Widget Function(
    BuildContext context,
    Future<void> Function(String raw) onRawPayload,
  )? scannerBuilder,
}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: AppRoutes.receiveQr,
        builder: (context, state) => const ReceiveQrScreen(),
      ),
      GoRoute(
        path: AppRoutes.scanQr,
        builder: (context, state) => ScanQrScreen(
          scannerBuilder: scannerBuilder,
        ),
      ),
      GoRoute(
        path: AppRoutes.qrPayConfirm,
        builder: (context, state) =>
            QrPayConfirmScreen(args: state.extra! as QrPayConfirmArgs),
      ),
      GoRoute(
        path: AppRoutes.transferReceipt,
        builder: (context, state) =>
            TransferReceiptScreen(receipt: state.extra! as TransferReceipt),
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
      transactionRepositoryProvider.overrideWithValue(
        _FakeTransactionRepository(),
      ),
      transferRepositoryProvider.overrideWithValue(transferRepo),
    ],
    child: MaterialApp.router(
      routerConfig: router,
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
        '333333333': const RecipientLookup(
          accountNo: '333333333',
          ownerName: 'Dara Coffee',
          currency: CurrencyCode.usd,
        ),
      };

  testWidgets(
    'ReceiveQrScreen renders KHQR standee, switches currency, and updates static/dynamic badge with amount',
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
        _buildTestRouter(
          accountRepo: accountRepo,
          transferRepo: transferRepo,
          initialLocation: AppRoutes.receiveQr,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My KHQR'), findsOneWidget);
      expect(find.text('Sokha Sender'), findsOneWidget);
      expect(find.text('111 111 111'), findsOneWidget);
      expect(find.text('Static KHQR (Any Amount)'), findsOneWidget);
      expect(
        find.textContaining('not connected to Bakong'),
        findsOneWidget,
      );

      // Enter optional amount -> flips to Dynamic KHQR.
      await tester.enterText(find.byType(TextField), '15.00');
      await tester.pumpAndSettle();
      expect(find.text('Dynamic KHQR (Fixed Amount)'), findsOneWidget);
      expect(find.text(r'$15.00'), findsOneWidget);

      // Switch to KHR wallet.
      await tester.tap(find.text('KHR • 222 222 222'));
      await tester.pumpAndSettle();
      expect(find.text('222 222 222'), findsOneWidget);
    },
  );

  testWidgets(
    'ScanQrScreen decodes dynamic KHQR, pays with PIN as qr_payment, shows receipt, and updates balance',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final accountRepo = _FakeAccountRepository([usdAccount, khrAccount]);
      final transferRepo = _FakeTransferRepository(
        directory: buildDirectory(),
        accountRepo: accountRepo,
      );

      final dynamicQr = KhqrCodec.encode(
        accountNo: '333333333',
        currency: CurrencyCode.usd,
        merchantName: 'Dara Coffee',
        amount: Money.parse('18.75', CurrencyCode.usd),
      );

      await tester.pumpWidget(
        _buildTestRouter(
          accountRepo: accountRepo,
          transferRepo: transferRepo,
          initialLocation: AppRoutes.scanQr,
          scannerBuilder: (context, onRawPayload) => Center(
            child: ElevatedButton(
              onPressed: () => onRawPayload(dynamicQr),
              child: const Text('Simulate Scan'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simulate Scan'));
      await tester.pumpAndSettle();

      expect(find.text('KHQR Payment'), findsOneWidget);
      expect(find.text('Dara Coffee'), findsOneWidget);
      expect(find.text(r'$18.75'), findsOneWidget);
      expect(find.text('Amount locked by dynamic KHQR'), findsOneWidget);

      await tester.tap(find.text('Pay Now'));
      await tester.pumpAndSettle();

      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(transferRepo.lastTransactionType, 'qr_payment');
      expect(transferRepo.lastAmount?.toDecimalString(), '18.75');
      expect(find.text('qr-tx-100'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('981.25 USD'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets(
    'ScanQrScreen shows error on invalid KHQR and self-QR without Paste or Mode toggle',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final accountRepo = _FakeAccountRepository([usdAccount]);
      final transferRepo = _FakeTransferRepository(
        directory: buildDirectory(),
        accountRepo: accountRepo,
      );

      final selfQr = KhqrCodec.encode(
        accountNo: '111111111',
        currency: CurrencyCode.usd,
        merchantName: 'Sokha Sender',
      );

      await tester.pumpWidget(
        _buildTestRouter(
          accountRepo: accountRepo,
          transferRepo: transferRepo,
          initialLocation: AppRoutes.scanQr,
          scannerBuilder: (context, onRawPayload) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton(
                  onPressed: () => onRawPayload('invalid-qr-string'),
                  child: const Text('Simulate Invalid QR'),
                ),
                ElevatedButton(
                  onPressed: () => onRawPayload(selfQr),
                  child: const Text('Simulate Self QR'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Paste dialog & Scan/My KHQR mode toggle are removed.
      expect(find.text('Paste KHQR'), findsNothing);
      expect(find.text('My KHQR'), findsNothing);

      // Invalid payload -> localized error card.
      await tester.tap(find.text('Simulate Invalid QR'));
      await tester.pumpAndSettle();
      expect(find.text('Not a valid Demo Bank KHQR code.'), findsOneWidget);

      // Scan self-QR -> shows same account error.
      await tester.tap(find.text('Simulate Self QR'));
      await tester.pumpAndSettle();
      expect(find.text('Cannot transfer to the same account.'), findsOneWidget);
    },
  );
}
