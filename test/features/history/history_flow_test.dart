import 'dart:async';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/domain/transaction_repository.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:demo_bank_app/features/history/presentation/transaction_detail_screen.dart';
import 'package:demo_bank_app/features/history/presentation/transaction_history_screen.dart';
import 'package:demo_bank_app/features/history/utils/receipt_pdf_generator.dart';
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
        fullName: 'Test User',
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
  _FakeTransactionRepository(this.transactions);
  final List<BankTransaction> transactions;

  @override
  Future<List<BankTransaction>> fetchRecentTransactions({
    required String accountId,
    int limit = 5,
  }) async {
    return transactions.take(limit).toList();
  }

  @override
  Future<List<BankTransaction>> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 20,
    int offset = 0,
  }) async {
    final search = filter.searchQuery?.trim().toLowerCase();
    final filtered = transactions.where((tx) {
      if (search != null && search.isNotEmpty) {
        final matchesNote = tx.note?.toLowerCase().contains(search) ?? false;
        final matchesAmount = tx.amount.toString().contains(search);
        if (!matchesNote && !matchesAmount) return false;
      }
      if (filter.currency != null && tx.currency != filter.currency) {
        return false;
      }
      return true;
    }).toList();

    return filtered.skip(offset).take(limit).toList();
  }

  @override
  Future<BankTransaction> mockDeposit({
    required String accountId,
    required Money amount,
    String? note,
  }) async {
    final tx = BankTransaction(
      id: 'mock-dep-1',
      accountId: accountId,
      fromAccount: null,
      toAccount: accountId,
      amount: amount,
      currency: amount.currency,
      type: TransactionType.deposit,
      status: TransactionStatus.success,
      counterpartyName: 'Self Deposit',
      counterpartyAccount: accountId,
      reference: 'DEP-MOCK-1',
      note: note ?? 'Demo deposit',
      createdAt: DateTime.now(),
    );
    transactions.insert(0, tx);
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
    final tx = BankTransaction(
      id: 'mock-trf-1',
      accountId: fromAccountId,
      fromAccount: fromAccountId,
      toAccount: toAccount,
      amount: amount,
      currency: amount.currency,
      type: TransactionType.transferOut,
      status: TransactionStatus.success,
      counterpartyName: counterpartyName ?? 'Dara Chan',
      counterpartyAccount: toAccount,
      reference: reference ?? 'TRF-MOCK-1',
      note: note ?? 'Demo transfer',
      createdAt: DateTime.now(),
    );
    transactions.insert(0, tx);
    return tx;
  }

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

  group('TransactionFilter domain tests', () {
    test('default filter properties', () {
      const filter = TransactionFilter();
      expect(filter.isDefault, isTrue);
      expect(filter.preset, DateFilterPreset.all);
      expect(filter.searchQuery, isNull);
    });

    test('effective dates compute correctly for today', () {
      const filter = TransactionFilter(preset: DateFilterPreset.today);
      expect(filter.isDefault, isFalse);
      expect(filter.effectiveStartDate, isNotNull);
      expect(filter.effectiveEndDate, isNotNull);
      expect(filter.effectiveStartDate!.hour, 0);
      expect(filter.effectiveEndDate!.hour, 23);
    });

    test('copyWith updates fields cleanly', () {
      const filter = TransactionFilter();
      final updated = filter.copyWith(
        searchQuery: 'groceries',
        currency: CurrencyCode.usd,
      );
      expect(updated.searchQuery, 'groceries');
      expect(updated.currency, CurrencyCode.usd);
      expect(updated.isDefault, isFalse);

      final cleared = updated.copyWith(clearSearch: true, clearCurrency: true);
      expect(cleared.isDefault, isTrue);
    });
  });

  group('Transaction History UI widget tests', () {
    final sampleTx1 = BankTransaction(
      id: 'tx-1234567890',
      fromAccount: 'acc-usd-1',
      toAccount: 'acc-usd-2',
      amount: Money.parse('45.00', CurrencyCode.usd),
      currency: CurrencyCode.usd,
      type: TransactionType.transfer,
      status: TransactionStatus.success,
      note: 'Dinner with friends',
      createdAt: DateTime(2026, 11, 12, 19, 30),
    );

    final sampleTx2 = BankTransaction(
      id: 'tx-0987654321',
      fromAccount: null,
      toAccount: 'acc-usd-1',
      amount: Money.parse('150.00', CurrencyCode.usd),
      currency: CurrencyCode.usd,
      type: TransactionType.qrPayment,
      status: TransactionStatus.success,
      note: 'Freelance design payout',
      createdAt: DateTime(2026, 11, 11, 14, 0),
    );

    testWidgets('renders history list, filters by search, and navigates to detail', (tester) async {
      final account = BankAccount(
        id: 'acc-usd-1',
        userId: 'u1',
        accountNo: '123456789',
        currency: CurrencyCode.usd,
        balance: Money.parse('1000.00', CurrencyCode.usd),
        createdAt: DateTime(2026),
      );

      final txRepo = _FakeTransactionRepository([sampleTx1, sampleTx2]);
      final accRepo = _FakeAccountRepository([account]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_SignedInAuthController.new),
            authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
            accountRepositoryProvider.overrideWithValue(accRepo),
            transactionRepositoryProvider.overrideWithValue(txRepo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TransactionHistoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dinner with friends'), findsOneWidget);
      expect(find.text('Freelance design payout'), findsOneWidget);

      // Search filtering
      await tester.enterText(find.byType(TextField), 'Dinner');
      await tester.pumpAndSettle();

      expect(find.text('Dinner with friends'), findsOneWidget);
      expect(find.text('Freelance design payout'), findsNothing);

      // Tap to open Detail Screen
      await tester.tap(find.text('Dinner with friends'));
      await tester.pumpAndSettle();

      expect(find.byType(TransactionDetailScreen), findsOneWidget);
      expect(find.text(l10n.transactionDetailTitle), findsOneWidget);
      expect(find.text('Dinner with friends'), findsOneWidget);

      // Tap Copy ID button
      await tester.tap(find.byTooltip(l10n.copyIdTooltip));
      await tester.pump();
      expect(find.text(l10n.idCopiedNotice), findsOneWidget);

      // Close detail screen
      await tester.ensureVisible(find.text(l10n.doneButton));
      await tester.tap(find.text(l10n.doneButton));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionDetailScreen), findsNothing);
    });

    testWidgets('opens filter bottom sheet and mock actions sheet', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final account = BankAccount(
        id: 'acc-usd-1',
        userId: 'u1',
        accountNo: '123456789',
        currency: CurrencyCode.usd,
        balance: Money.parse('1000.00', CurrencyCode.usd),
        createdAt: DateTime(2026),
      );

      final txRepo = _FakeTransactionRepository([sampleTx1, sampleTx2]);
      final accRepo = _FakeAccountRepository([account]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_SignedInAuthController.new),
            authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
            accountRepositoryProvider.overrideWithValue(accRepo),
            transactionRepositoryProvider.overrideWithValue(txRepo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TransactionHistoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap tune/filter icon in AppBar
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();

      expect(find.text(l10n.filterBottomSheetTitle), findsOneWidget);
      expect(find.text(l10n.applyFiltersButton), findsOneWidget);

      // Tap Apply to close
      await tester.tap(find.text(l10n.applyFiltersButton));
      await tester.pumpAndSettle();
      expect(find.text(l10n.filterBottomSheetTitle), findsNothing);

      // Tap "+ Demo Actions" button
      await tester.tap(find.text(l10n.mockActionsTitle));
      await tester.pumpAndSettle();

      expect(find.text(l10n.mockDepositButton), findsWidgets);
      expect(find.text(l10n.mockTransferButton), findsWidgets);
    });

    test('ReceiptPdfGenerator generates valid PDF bytes', () async {
      final pdfBytes = await ReceiptPdfGenerator.generateReceiptPdf(
        transaction: sampleTx1,
        locale: 'en',
      );
      expect(pdfBytes, isNotEmpty);
      // PDF documents start with '%PDF-'
      expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
    });
  });
}

