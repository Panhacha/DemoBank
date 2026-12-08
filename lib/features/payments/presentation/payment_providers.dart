import 'dart:convert';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/demo/demo_sandbox.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/payments/data/supabase_payment_repository.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/payments/domain/payment_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  if (ref.watch(demoSandboxActiveProvider)) {
    return ref.watch(demoSandboxProvider);
  }
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabasePaymentRepository(Supabase.instance.client);
  }
  return const EmptyPaymentRepository();
});

class SavedBillersNotifier extends AsyncNotifier<List<SavedBillerFavorite>> {
  static const _storageKey = 'bill_saved_favorites_v1';

  @override
  Future<List<SavedBillerFavorite>> build() async {
    try {
      final raw = await ref.read(secureStorageProvider).read(_storageKey);
      if (raw == null || raw.trim().isEmpty) {
        return const [];
      }
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(SavedBillerFavorite.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveFavorite({
    required Biller biller,
    required String customerNumber,
    String? nickname,
  }) async {
    final cleanNo = customerNumber.trim();
    if (cleanNo.isEmpty) return;

    final existing = List<SavedBillerFavorite>.from(state.asData?.value ?? []);
    existing.removeWhere(
      (f) => f.billerId == biller.id && f.customerNumber == cleanNo,
    );
    final label = (nickname == null || nickname.trim().isEmpty)
        ? '${biller.effectiveCode} • $cleanNo'
        : nickname.trim();

    final item = SavedBillerFavorite(
      id: 'fav-${biller.id}-$cleanNo',
      billerId: biller.id,
      billerCode: biller.effectiveCode,
      nickname: label,
      customerNumber: cleanNo,
    );
    final updated = [item, ...existing];
    state = AsyncData(updated);
    await _persist(updated);
  }

  Future<void> removeFavorite(String id) async {
    final existing = List<SavedBillerFavorite>.from(state.asData?.value ?? []);
    existing.removeWhere((f) => f.id == id);
    state = AsyncData(existing);
    await _persist(existing);
  }

  Future<void> _persist(List<SavedBillerFavorite> items) async {
    try {
      await ref.read(secureStorageProvider).write(
            _storageKey,
            jsonEncode(items.map((e) => e.toJson()).toList()),
          );
    } catch (_) {}
  }
}

final savedBillersProvider =
    AsyncNotifierProvider<SavedBillersNotifier, List<SavedBillerFavorite>>(
  SavedBillersNotifier.new,
);

class BillPaymentController extends Notifier<BillPaymentStateModel> {
  @override
  BillPaymentStateModel build() {
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final selectedAcc = ref.watch(selectedAccountProvider) ??
        (accounts.isNotEmpty ? accounts.first : null);
    final saved = ref.watch(savedBillersProvider).asData?.value ?? const [];

    return BillPaymentStateModel(
      status: BillPaymentStatus.idle,
      billers: Biller.allBillers.map((b) => b.toSuiteJson()).toList(),
      savedBillers: saved,
      sourceAccounts: [
        for (final acc in accounts)
          BillSourceAccountSnapshot(
            id: acc.id,
            label: acc.nickname?.trim().isNotEmpty == true
                ? acc.nickname!.trim()
                : '${acc.currency.code} Wallet',
            accountNumber: acc.formattedAccountNo,
            balance: SuiteMoneyAmount.fromMoney(acc.balance),
            isActive: acc.status == AccountStatus.active,
          ),
      ],
      form: BillPaymentFormModel(
        selectedBillerId: Biller.utilityBillers.first.id,
        customerNumber: '',
        sourceAccountId: selectedAcc?.id,
        currency: SuiteCurrencyCode.fromMoneyCurrency(
          selectedAcc?.currency ?? CurrencyCode.usd,
        ),
        saveAsFavorite: false,
      ),
    );
  }

  void updateFilters({
    String? searchQuery,
    BillerCategoryFilter? selectedCategory,
  }) {
    state = BillPaymentStateModel(
      status: state.status,
      errorMessage: state.errorMessage,
      searchQuery: searchQuery ?? state.searchQuery,
      selectedCategory: selectedCategory ?? state.selectedCategory,
      billers: state.billers,
      savedBillers: state.savedBillers,
      sourceAccounts: state.sourceAccounts,
      form: state.form,
      inquiry: state.inquiry,
      receipt: state.receipt,
    );
  }

  void updateForm({
    String? selectedBillerId,
    String? customerNumber,
    String? sourceAccountId,
    SuiteCurrencyCode? currency,
    double? amount,
    bool? saveAsFavorite,
    String? favoriteNickname,
    bool clearInquiry = false,
  }) {
    final newForm = BillPaymentFormModel(
      selectedBillerId: selectedBillerId ?? state.form.selectedBillerId,
      customerNumber: customerNumber ?? state.form.customerNumber,
      sourceAccountId: sourceAccountId ?? state.form.sourceAccountId,
      currency: currency ?? state.form.currency,
      amount: amount ?? state.form.amount,
      saveAsFavorite: saveAsFavorite ?? state.form.saveAsFavorite,
      favoriteNickname: favoriteNickname ?? state.form.favoriteNickname,
      authMethod: state.form.authMethod,
    );
    state = BillPaymentStateModel(
      status: state.status,
      errorMessage: null,
      searchQuery: state.searchQuery,
      selectedCategory: state.selectedCategory,
      billers: state.billers,
      savedBillers: state.savedBillers,
      sourceAccounts: state.sourceAccounts,
      form: newForm,
      inquiry: clearInquiry ? null : state.inquiry,
      receipt: state.receipt,
    );
  }

  Future<BillInquiryModel?> inquireBill({
    required Biller biller,
    required String customerNumber,
    required CurrencyCode currency,
  }) async {
    final cleanId = customerNumber.trim();
    if (cleanId.isEmpty) return null;

    state = BillPaymentStateModel(
      status: BillPaymentStatus.inquiring,
      errorMessage: null,
      searchQuery: state.searchQuery,
      selectedCategory: state.selectedCategory,
      billers: state.billers,
      savedBillers: state.savedBillers,
      sourceAccounts: state.sourceAccounts,
      form: state.form,
      inquiry: null,
      receipt: state.receipt,
    );

    // Deterministic bill lookup derived from customer ID hash
    await Future<void>.delayed(const Duration(milliseconds: 220));
    final seed = cleanId.codeUnits.fold<int>(0, (acc, c) => acc + c);
    final usdCents = ((seed % 75) + 12) * 100 + ((seed * 17) % 90);
    final minor = currency == CurrencyCode.khr
        ? BigInt.from(((seed % 18) + 4) * 1000000)
        : BigInt.from(usdCents);
    final dueMoney = Money.fromMinorUnits(minor, currency);
    final now = DateTime.now();
    final dueDate = DateFormat('yyyy-MM-dd')
        .format(DateTime(now.year, now.month, now.day + 7));
    final period = DateFormat('MMMM yyyy').format(now);

    const names = [
      'Sokha Meas',
      'Dara Vong',
      'Bopha Chan',
      'Visal Keo',
      'Nary Pich',
    ];
    final customerName = names[seed % names.length];

    final inquiry = BillInquiryModel(
      isVerified: true,
      billReference: '${biller.effectiveCode}-${cleanId.toUpperCase()}',
      customerName: customerName,
      dueAmount: SuiteMoneyAmount.fromMoney(dueMoney),
      dueDate: dueDate,
      billingPeriod: period,
    );

    state = BillPaymentStateModel(
      status: BillPaymentStatus.readyToPay,
      errorMessage: null,
      searchQuery: state.searchQuery,
      selectedCategory: state.selectedCategory,
      billers: state.billers,
      savedBillers: state.savedBillers,
      sourceAccounts: state.sourceAccounts,
      form: BillPaymentFormModel(
        selectedBillerId: biller.id,
        customerNumber: cleanId,
        sourceAccountId: state.form.sourceAccountId,
        currency: SuiteCurrencyCode.fromMoneyCurrency(currency),
        amount: inquiry.dueAmount.amount,
        saveAsFavorite: state.form.saveAsFavorite,
        favoriteNickname: state.form.favoriteNickname,
        authMethod: state.form.authMethod,
      ),
      inquiry: inquiry,
      receipt: state.receipt,
    );
    return inquiry;
  }

  void setSuccessReceipt({
    required PaymentReceipt receipt,
    String? customerName,
  }) {
    state = BillPaymentStateModel(
      status: BillPaymentStatus.success,
      errorMessage: null,
      searchQuery: state.searchQuery,
      selectedCategory: state.selectedCategory,
      billers: state.billers,
      savedBillers: state.savedBillers,
      sourceAccounts: state.sourceAccounts,
      form: state.form,
      inquiry: state.inquiry,
      receipt: BillPaymentReceiptModel(
        transactionId: receipt.transactionId,
        referenceId: receipt.transactionId,
        status: SuiteTxStatus.completed,
        billerName: receipt.billerName,
        customerNumber: receipt.reference,
        customerName: customerName ?? receipt.customerName,
        amountPaid: SuiteMoneyAmount.fromMoney(receipt.amount),
        fee: SuiteMoneyAmount.fromMoney(
          receipt.fee ??
              Money.fromMinorUnits(BigInt.zero, receipt.amount.currency),
        ),
        paidAt: receipt.timestamp,
      ),
    );
  }
}

final billPaymentStateProvider =
    NotifierProvider<BillPaymentController, BillPaymentStateModel>(
  BillPaymentController.new,
);
