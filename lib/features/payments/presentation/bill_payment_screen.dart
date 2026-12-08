import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:demo_bank_app/features/banking_suite/domain/mono_red_tokens.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/payments/presentation/payment_providers.dart';
import 'package:demo_bank_app/features/payments/presentation/payment_receipt_screen.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/features/transfer/presentation/widgets/pin_confirm_sheet.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class BillPaymentScreen extends ConsumerStatefulWidget {
  const BillPaymentScreen({
    super.key,
    this.initialBiller,
  });

  final Biller? initialBiller;

  @override
  ConsumerState<BillPaymentScreen> createState() => _BillPaymentScreenState();
}

class _BillPaymentScreenState extends ConsumerState<BillPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _refController = TextEditingController();
  final _amountController = TextEditingController();
  final _searchController = TextEditingController();
  final _nicknameController = TextEditingController();

  late Biller _selectedBiller;
  String? _selectedAccountId;
  bool _saveAsFavorite = false;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedBiller = widget.initialBiller ?? Biller.utilityBillers.first;
  }

  @override
  void dispose() {
    _refController.dispose();
    _amountController.dispose();
    _searchController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  BankAccount? _resolveSourceAccount(List<BankAccount> accounts) {
    if (accounts.isEmpty) return null;
    if (_selectedAccountId != null) {
      for (final a in accounts) {
        if (a.id == _selectedAccountId) return a;
      }
    }
    return ref.read(selectedAccountProvider) ?? accounts.first;
  }

  Future<void> _showAccountPicker(
    BuildContext context,
    List<BankAccount> accounts,
    BankAccount current,
    bool isKm,
  ) async {
    if (accounts.length <= 1) return;
    final picked = await showModalBottomSheet<BankAccount>(
      context: context,
      backgroundColor: MonoRedTokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isKm ? 'ជ្រើសរើសគណនីទូទាត់' : 'Select Source Account',
                style: const TextStyle(
                  color: MonoRedTokens.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              for (final acc in accounts)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  selected: acc.id == current.id,
                  selectedTileColor: MonoRedTokens.accentRedSoft,
                  leading: Icon(
                    Icons.account_balance_wallet_outlined,
                    color: acc.id == current.id
                        ? MonoRedTokens.accentRed
                        : MonoRedTokens.textSecondary,
                  ),
                  title: Text(
                    '${acc.nickname?.isNotEmpty == true ? acc.nickname! : '${acc.currency.code} Wallet'} (${acc.formattedAccountNo})',
                    style: const TextStyle(
                      color: MonoRedTokens.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: Text(
                    acc.effectiveAvailableBalance.format(),
                    style: const TextStyle(
                      color: MonoRedTokens.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontFeatures: MonoRedTokens.tabularNums,
                    ),
                  ),
                  onTap: () => Navigator.of(ctx).pop(acc),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedAccountId = picked.id;
      });
      ref.read(billPaymentStateProvider.notifier).updateForm(
            sourceAccountId: picked.id,
            currency: SuiteCurrencyCode.fromMoneyCurrency(picked.currency),
            clearInquiry: true,
          );
    }
  }

  Future<void> _checkBillInquiry(BankAccount account, bool isKm) async {
    final customerNo = _refController.text.trim();
    if (customerNo.isEmpty) {
      setState(() {
        _errorMessage = isKm
            ? 'សូមបញ្ចូលលេខសម្គាល់អតិថិជនជាមុនសិន'
            : 'Enter customer ID before checking bill';
      });
      return;
    }

    setState(() => _errorMessage = null);
    final inquiry = await ref.read(billPaymentStateProvider.notifier).inquireBill(
          biller: _selectedBiller,
          customerNumber: customerNo,
          currency: account.currency,
        );
    if (!mounted || inquiry == null) return;
    setState(() {
      _amountController.text = account.currency == CurrencyCode.khr
          ? inquiry.dueAmount.amount.toStringAsFixed(0)
          : inquiry.dueAmount.amount.toStringAsFixed(2);
    });
  }

  Future<void> _handlePayBill(BankAccount account) async {
    if (!_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context);
    final locale = ref.read(localeProvider).languageCode;
    final isKm = locale == 'km';

    Money? money;
    try {
      money = Money.parse(_amountController.text.trim(), account.currency);
    } catch (_) {
      setState(() => _errorMessage = l10n.validationInvalidAmount);
      return;
    }

    if (money.isZero || money.isNegative) {
      setState(() => _errorMessage = l10n.validationInvalidAmount);
      return;
    }

    if (account.balance.minorUnits < money.minorUnits) {
      setState(() => _errorMessage = l10n.transferErrorInsufficientFunds);
      return;
    }

    setState(() {
      _errorMessage = null;
    });

    final reference = _refController.text.trim();
    final formattedAmount = money.format(locale: locale);
    final inquiry = ref.read(billPaymentStateProvider).inquiry;
    final payType = _selectedBiller.category == PaymentCategory.mobileTopUp
        ? 'top_up'
        : 'bill_payment';

    late PaymentReceipt receipt;

    final result = await PinConfirmSheet.show(
      context,
      formattedAmount: formattedAmount,
      onAuthorizePin: (pin) async {
        final rawReceipt =
            await ref.read(paymentRepositoryProvider).executePayment(
                  fromAccountId: account.id,
                  amount: money!,
                  type: payType,
                  biller: _selectedBiller.name,
                  reference: reference,
                  pin: pin,
                );
        receipt = PaymentReceipt(
          transactionId: rawReceipt.transactionId,
          billerName: rawReceipt.billerName,
          reference: rawReceipt.reference,
          amount: rawReceipt.amount,
          timestamp: rawReceipt.timestamp,
          isTopUp: rawReceipt.isTopUp,
          customerName: inquiry?.customerName,
          fee: Money.fromMinorUnits(BigInt.zero, account.currency),
        );
        return receipt.transactionId;
      },
    );

    if (!mounted || result == null) return;

    switch (result) {
      case PinConfirmFailed(:final failure):
        setState(() => _errorMessage = failure.localizedMessage(l10n));
      case PinConfirmAuthorized():
        setState(() => _isSubmitting = true);

        if (_saveAsFavorite) {
          await ref.read(savedBillersProvider.notifier).saveFavorite(
                biller: _selectedBiller,
                customerNumber: reference,
                nickname: _nicknameController.text,
              );
        }

        ref.read(billPaymentStateProvider.notifier).setSuccessReceipt(
              receipt: receipt,
              customerName: inquiry?.customerName,
            );

        final notif = NotificationItem(
          id: 'notif-${receipt.transactionId}',
          title: isKm ? 'បង់វិក្កយបត្រជោគជ័យ' : 'Bill Payment Success',
          body: isKm
              ? 'អ្នកបានបង់វិក្កយបត្រចំនួន ${money.formatBanking(locale: locale)} ទៅកាន់ ${_selectedBiller.name} ($reference) ជោគជ័យ។'
              : 'You successfully paid ${money.formatBanking(locale: locale)} to ${_selectedBiller.name} ($reference).',
          timestamp: receipt.timestamp,
          isRead: false,
        );
        ref.read(notificationsProvider.notifier).addNotification(notif);

        await Future.wait([
          ref.read(accountsProvider.notifier).refresh(),
          ref.read(recentTransactionsProvider.notifier).refresh(),
        ]);
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => PaymentReceiptScreen(receipt: receipt),
          ),
        );
    }
  }

  List<Biller> _filteredBillers(BillPaymentStateModel billState) {
    final q = billState.searchQuery.trim().toLowerCase();
    final cat = billState.selectedCategory;
    final sourceList = (cat == BillerCategoryFilter.all && q.isEmpty)
        ? Biller.utilityBillers
        : Biller.allBillers;

    return sourceList.where((b) {
      if (cat != BillerCategoryFilter.all && b.suiteCategory != cat) {
        return false;
      }
      if (q.isEmpty) return true;
      return b.name.toLowerCase().contains(q) ||
          b.nameKh.toLowerCase().contains(q) ||
          b.nameEn.toLowerCase().contains(q) ||
          b.effectiveCode.toLowerCase().contains(q);
    }).toList();
  }

  String _categoryLabel(BillerCategoryFilter cat, bool isKm) => switch (cat) {
        BillerCategoryFilter.all => isKm ? 'ទាំងអស់' : 'All',
        BillerCategoryFilter.electricity => isKm ? 'អគ្គិសនី' : 'Electricity',
        BillerCategoryFilter.water => isKm ? 'ទឹកស្អាត' : 'Water',
        BillerCategoryFilter.internet => isKm ? 'អ៊ីនធឺណិត' : 'Internet',
        BillerCategoryFilter.mobile => isKm ? 'ទូរស័ព្ទ' : 'Mobile',
        BillerCategoryFilter.other => isKm ? 'ផ្សេងៗ' : 'Other',
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final accounts = ref.watch(accountsProvider).asData?.value ?? [];
    final selectedAccount = _resolveSourceAccount(accounts);
    final billState = ref.watch(billPaymentStateProvider);
    final savedBillers = ref.watch(savedBillersProvider).asData?.value ?? [];
    final visibleBillers = _filteredBillers(billState);
    final currency = selectedAccount?.currency ?? CurrencyCode.usd;

    final primaryText = isDark ? MonoRedTokens.textPrimary : theme.colorScheme.onSurface;
    final secondaryText = isDark ? MonoRedTokens.textSecondary : theme.colorScheme.onSurfaceVariant;
    final surfaceBg = isDark ? MonoRedTokens.surface : Colors.white;
    final elevatedBg = isDark ? MonoRedTokens.surfaceElevated : theme.colorScheme.surfaceContainerHighest;
    final borderCol = isDark ? MonoRedTokens.border : Colors.black.withValues(alpha: 0.08);

    const specCategories = [
      BillerCategoryFilter.all,
      BillerCategoryFilter.electricity,
      BillerCategoryFilter.water,
      BillerCategoryFilter.internet,
      BillerCategoryFilter.mobile,
    ];

    return Scaffold(
      backgroundColor: isDark ? MonoRedTokens.background : null,
      appBar: AppBar(
        backgroundColor: isDark ? MonoRedTokens.background : null,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: primaryText),
        title: Text(
          l10n.billPaymentTitle,
          style: TextStyle(
            color: primaryText,
            fontSize: MonoRedTokens.titleSize,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: selectedAccount == null
            ? const Center(
                child: CircularProgressIndicator(
                  color: MonoRedTokens.accentRed,
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  MonoRedTokens.screenPadding,
                  12,
                  MonoRedTokens.screenPadding,
                  24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: MonoRedTokens.accentRedSoft,
                                borderRadius: BorderRadius.circular(
                                  MonoRedTokens.inputRadius,
                                ),
                                border: Border.all(
                                  color: MonoRedTokens.accentRed
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: MonoRedTokens.accentRed,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],

                          // Search Bar (TextField so TextFormField indices stay stable)
                          TextField(
                            controller: _searchController,
                            style: TextStyle(color: primaryText),
                            onChanged: (val) => ref
                                .read(billPaymentStateProvider.notifier)
                                .updateFilters(searchQuery: val),
                            decoration: InputDecoration(
                              hintText: isKm
                                  ? 'ស្វែងរកក្រុមហ៊ុន ឬសេវាកម្ម...'
                                  : 'Search billers or services...',
                              hintStyle: const TextStyle(
                                color: MonoRedTokens.textMuted,
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                color: secondaryText,
                              ),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: Icon(
                                        Icons.clear_rounded,
                                        size: 18,
                                        color: secondaryText,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        ref
                                            .read(billPaymentStateProvider
                                                .notifier)
                                            .updateFilters(searchQuery: '');
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: surfaceBg,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  MonoRedTokens.inputRadius,
                                ),
                                borderSide: BorderSide(color: borderCol),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  MonoRedTokens.inputRadius,
                                ),
                                borderSide: const BorderSide(
                                  color: MonoRedTokens.accentRed,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Category Filter Chips
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final cat in specCategories)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(
                                        _categoryLabel(cat, isKm),
                                        style: TextStyle(
                                          fontSize: MonoRedTokens.captionSize,
                                          fontWeight: FontWeight.w700,
                                          color: billState.selectedCategory == cat
                                              ? MonoRedTokens.onAccentWhite
                                              : secondaryText,
                                        ),
                                      ),
                                      selected: billState.selectedCategory == cat,
                                      selectedColor: MonoRedTokens.accentWhite,
                                      backgroundColor: surfaceBg,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          MonoRedTokens.pillRadius,
                                        ),
                                      ),
                                      side: BorderSide(
                                        color: billState.selectedCategory == cat
                                            ? MonoRedTokens.accentWhite
                                            : borderCol,
                                      ),
                                      onSelected: (_) => ref
                                          .read(
                                              billPaymentStateProvider.notifier)
                                          .updateFilters(selectedCategory: cat),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Saved Favorite Billers Horizontal List
                          if (savedBillers.isNotEmpty) ...[
                            Text(
                              isKm ? 'វិក្កយបត្រដែលបានរក្សាទុក' : 'Saved Billers',
                              style: TextStyle(
                                fontSize: MonoRedTokens.captionSize,
                                fontWeight: FontWeight.w700,
                                color: secondaryText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final fav in savedBillers)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: InputChip(
                                        backgroundColor: surfaceBg,
                                        side: BorderSide(color: borderCol),
                                        avatar: const Icon(
                                          Icons.bookmark_rounded,
                                          size: 16,
                                          color: MonoRedTokens.accentRed,
                                        ),
                                        label: Text(
                                          fav.nickname,
                                          style: TextStyle(color: primaryText),
                                        ),
                                        deleteIconColor: secondaryText,
                                        onPressed: () {
                                          final match = Biller.allBillers
                                              .where((b) => b.id == fav.billerId)
                                              .firstOrNull;
                                          if (match != null) {
                                            setState(() {
                                              _selectedBiller = match;
                                              _refController.text =
                                                  fav.customerNumber;
                                            });
                                            ref
                                                .read(billPaymentStateProvider
                                                    .notifier)
                                                .updateForm(
                                                  selectedBillerId: match.id,
                                                  customerNumber:
                                                      fav.customerNumber,
                                                  clearInquiry: true,
                                                );
                                          }
                                        },
                                        onDeleted: () => ref
                                            .read(savedBillersProvider.notifier)
                                            .removeFavorite(fav.id),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],

                          // Biller 2-Col Featured Grid
                          Text(
                            l10n.selectBillerLabel,
                            style: TextStyle(
                              color: primaryText,
                              fontSize: MonoRedTokens.bodySize,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: MonoRedTokens.itemGap),
                          if (visibleBillers.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: surfaceBg,
                                borderRadius: BorderRadius.circular(
                                  MonoRedTokens.cardRadius,
                                ),
                                border: Border.all(color: borderCol),
                              ),
                              child: Text(
                                isKm
                                    ? 'រកមិនឃើញក្រុមហ៊ុនត្រូវតាមការស្វែងរកទេ'
                                    : 'No matching biller found.',
                                style: TextStyle(color: secondaryText),
                                textAlign: TextAlign.center,
                              ),
                            )
                          else
                            GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: MonoRedTokens.itemGap,
                              crossAxisSpacing: MonoRedTokens.itemGap,
                              childAspectRatio: 1.52,
                              children: [
                                for (final b in visibleBillers)
                                  _UtilityBillerCard(
                                    biller: b,
                                    isSelected: _selectedBiller.id == b.id,
                                    onTap: () {
                                      setState(() => _selectedBiller = b);
                                      ref
                                          .read(
                                              billPaymentStateProvider.notifier)
                                          .updateForm(
                                            selectedBillerId: b.id,
                                            clearInquiry: true,
                                          );
                                    },
                                  ),
                              ],
                            ),
                          const SizedBox(height: MonoRedTokens.sectionGap),

                          // Bill Details Form Card
                          Container(
                            padding:
                                const EdgeInsets.all(MonoRedTokens.cardPadding),
                            decoration: BoxDecoration(
                              color: surfaceBg,
                              borderRadius: BorderRadius.circular(
                                MonoRedTokens.cardRadius,
                              ),
                              border: Border.all(color: borderCol),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Consumer / Bill Account ID Input (FIRST TextFormField)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _refController,
                                        style: TextStyle(color: primaryText),
                                        textInputAction: TextInputAction.next,
                                        onChanged: (v) => ref
                                            .read(billPaymentStateProvider
                                                .notifier)
                                            .updateForm(
                                              customerNumber: v,
                                              clearInquiry: true,
                                            ),
                                        decoration: InputDecoration(
                                          labelText:
                                              l10n.billReferenceLabel,
                                          hintText: _selectedBiller
                                              .customerIdPlaceholder,
                                          labelStyle: TextStyle(
                                            color: secondaryText,
                                          ),
                                          prefixIcon: Icon(
                                            Icons.receipt_long_rounded,
                                            color: isDark
                                                ? MonoRedTokens.textPrimary
                                                : null,
                                          ),
                                          filled: true,
                                          fillColor: elevatedBg,
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              MonoRedTokens.inputRadius,
                                            ),
                                            borderSide: BorderSide(
                                              color: borderCol,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              MonoRedTokens.inputRadius,
                                            ),
                                            borderSide: const BorderSide(
                                              color: MonoRedTokens.accentRed,
                                            ),
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              MonoRedTokens.inputRadius,
                                            ),
                                          ),
                                        ),
                                        validator: (val) {
                                          if (val == null ||
                                              val.trim().isEmpty) {
                                            return l10n.validationBillReference;
                                          }
                                          return null;
                                        },
                                      ),
                                    ),
                                    if (_selectedBiller.supportsBillInquiry) ...[
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        height: 54,
                                        child: FilledButton(
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                MonoRedTokens.accentRedSoft,
                                            foregroundColor:
                                                MonoRedTokens.accentRed,
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                MonoRedTokens.inputRadius,
                                              ),
                                              side: BorderSide(
                                                color: MonoRedTokens.accentRed
                                                    .withValues(alpha: 0.45),
                                              ),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                          ),
                                          onPressed: billState.status ==
                                                  BillPaymentStatus.inquiring
                                              ? null
                                              : () => _checkBillInquiry(
                                                    selectedAccount,
                                                    isKm,
                                                  ),
                                          child: billState.status ==
                                                  BillPaymentStatus.inquiring
                                              ? const SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color:
                                                        MonoRedTokens.accentRed,
                                                  ),
                                                )
                                              : Text(
                                                  isKm
                                                      ? 'ពិនិត្យវិក្កយបត្រ'
                                                      : 'Check',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),

                                // Verified Inquiry Result Preview Card
                                if (billState.inquiry != null &&
                                    billState.inquiry!.isVerified) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: elevatedBg,
                                      borderRadius: BorderRadius.circular(
                                        MonoRedTokens.inputRadius,
                                      ),
                                      border: Border.all(
                                        color: MonoRedTokens.accentRed
                                            .withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.verified_rounded,
                                              size: 16,
                                              color: MonoRedTokens.accentRed,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                '${billState.inquiry!.customerName} (${billState.inquiry!.billReference ?? ""})',
                                                style: TextStyle(
                                                  color: primaryText,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          isKm
                                              ? 'ទឹកប្រាក់ត្រូវបង់៖ ${billState.inquiry!.dueAmount.formatted ?? ""} • ផុតកំណត់៖ ${billState.inquiry!.dueDate ?? ""}'
                                              : 'Due: ${billState.inquiry!.dueAmount.formatted ?? ""} • Due Date: ${billState.inquiry!.dueDate ?? ""}',
                                          style: TextStyle(
                                            color: secondaryText,
                                            fontSize: 12,
                                            fontFeatures:
                                                MonoRedTokens.tabularNums,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),

                                // Amount Input (LAST TextFormField)
                                TextFormField(
                                  controller: _amountController,
                                  style: TextStyle(
                                    color: primaryText,
                                    fontFeatures: MonoRedTokens.tabularNums,
                                  ),
                                  onChanged: (_) => setState(() {}),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  textInputAction: TextInputAction.done,
                                  decoration: InputDecoration(
                                    labelText:
                                        '${l10n.amountLabel} (${currency.symbol})',
                                    labelStyle: TextStyle(color: secondaryText),
                                    prefixIcon: Icon(
                                      Icons.attach_money_rounded,
                                      color: isDark
                                          ? MonoRedTokens.accentRed
                                          : null,
                                    ),
                                    filled: true,
                                    fillColor: elevatedBg,
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        MonoRedTokens.inputRadius,
                                      ),
                                      borderSide: BorderSide(color: borderCol),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        MonoRedTokens.inputRadius,
                                      ),
                                      borderSide: const BorderSide(
                                        color: MonoRedTokens.accentRed,
                                      ),
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        MonoRedTokens.inputRadius,
                                      ),
                                    ),
                                  ),
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) {
                                      return l10n.validationInvalidAmount;
                                    }
                                    try {
                                      final m =
                                          Money.parse(val.trim(), currency);
                                      if (m.isZero || m.isNegative) {
                                        return l10n.validationInvalidAmount;
                                      }
                                    } catch (_) {
                                      return l10n.validationInvalidAmount;
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 12),

                                // Quick Amount Presets
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final preset in currency ==
                                            CurrencyCode.usd
                                        ? const [
                                            ('5', '\$5'),
                                            ('10', '\$10'),
                                            ('25', '\$25'),
                                            ('50', '\$50'),
                                            ('100', '\$100'),
                                          ]
                                        : const [
                                            ('20000', '20,000 ៛'),
                                            ('50000', '50,000 ៛'),
                                            ('100000', '100,000 ៛'),
                                            ('200000', '200,000 ៛'),
                                          ])
                                      Builder(
                                        builder: (context) {
                                          final selected =
                                              _amountController.text.trim() ==
                                                  preset.$1;
                                          return ActionChip(
                                            label: Text(preset.$2),
                                            labelStyle: TextStyle(
                                              fontSize:
                                                  MonoRedTokens.captionSize,
                                              fontWeight: selected
                                                  ? FontWeight.w700
                                                  : FontWeight.w600,
                                              fontFeatures:
                                                  MonoRedTokens.tabularNums,
                                              color: selected
                                                  ? MonoRedTokens.onAccentRed
                                                  : secondaryText,
                                            ),
                                            backgroundColor: selected
                                                ? MonoRedTokens.accentRed
                                                : elevatedBg,
                                            side: BorderSide(
                                              color: selected
                                                  ? MonoRedTokens.accentRed
                                                  : borderCol,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                MonoRedTokens.pillRadius,
                                              ),
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _amountController.text =
                                                    preset.$1;
                                              });
                                            },
                                          );
                                        },
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),

                                // Save as favorite toggle (no ListTile inside DecoratedBox)
                                InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => setState(
                                    () => _saveAsFavorite = !_saveAsFavorite,
                                  ),
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 4),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            isKm
                                                ? 'រក្សាទុកជាគណនីពេញចិត្ត'
                                                : 'Save as favorite biller',
                                            style: TextStyle(
                                              color: primaryText,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        Switch.adaptive(
                                          value: _saveAsFavorite,
                                          activeTrackColor:
                                              MonoRedTokens.accentRed,
                                          onChanged: (v) {
                                            setState(() => _saveAsFavorite = v);
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_saveAsFavorite) ...[
                                  TextField(
                                    controller: _nicknameController,
                                    style: TextStyle(color: primaryText),
                                    decoration: InputDecoration(
                                      hintText: isKm
                                          ? 'ឈ្មោះចំណាំ (ឧ. អគ្គិសនីផ្ទះ)'
                                          : 'Nickname (e.g. Home Electricity)',
                                      hintStyle: const TextStyle(
                                        color: MonoRedTokens.textMuted,
                                      ),
                                      filled: true,
                                      fillColor: elevatedBg,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          MonoRedTokens.inputRadius,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: MonoRedTokens.sectionGap),

                          // Source Account Selector
                          InkWell(
                            borderRadius: BorderRadius.circular(
                              MonoRedTokens.cardRadius,
                            ),
                            onTap: accounts.length > 1
                                ? () => _showAccountPicker(
                                      context,
                                      accounts,
                                      selectedAccount,
                                      isKm,
                                    )
                                : null,
                            child: Container(
                              decoration: BoxDecoration(
                                color: surfaceBg,
                                borderRadius: BorderRadius.circular(
                                  MonoRedTokens.cardRadius,
                                ),
                                border: Border.all(color: borderCol),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: elevatedBg,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        Icons.account_balance_wallet_outlined,
                                        size: 18,
                                        color: primaryText,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            l10n.receiptFromAccountLabel,
                                            style: TextStyle(
                                              color: secondaryText,
                                              fontSize:
                                                  MonoRedTokens.captionSize,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${selectedAccount.currency.code} Wallet (${selectedAccount.formattedAccountNo})',
                                            style: TextStyle(
                                              color: primaryText,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          selectedAccount
                                              .effectiveAvailableBalance
                                              .format(),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                            color: primaryText,
                                            fontFeatures:
                                                MonoRedTokens.tabularNums,
                                          ),
                                        ),
                                        if (accounts.length > 1)
                                          Text(
                                            isKm ? 'ប្ដូរ' : 'Switch',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: MonoRedTokens.accentRed,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),

                          // Pay Bill CTA (#E5484D background, #FFFFFF text)
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: MonoRedTokens.accentRed,
                              foregroundColor: MonoRedTokens.onAccentRed,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  MonoRedTokens.buttonRadius,
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                            onPressed: _isSubmitting
                                ? null
                                : () => _handlePayBill(selectedAccount),
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: MonoRedTokens.onAccentRed,
                                    ),
                                  )
                                : Text(
                                    l10n.payBillButton,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 16,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _UtilityBillerCard extends StatelessWidget {
  const _UtilityBillerCard({
    required this.biller,
    required this.isSelected,
    required this.onTap,
  });

  final Biller biller;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final parenIdx = biller.name.indexOf('(');
    final shortTitle = parenIdx > 0
        ? biller.name.substring(0, parenIdx).trim()
        : biller.name.split(' ').first;
    final subTitle = parenIdx > 0
        ? biller.name
            .substring(parenIdx)
            .replaceAll('(', '')
            .replaceAll(')', '')
            .trim()
        : biller.name;

    final cardBg = isSelected
        ? MonoRedTokens.accentRedSoft
        : (isDark
            ? MonoRedTokens.surface
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45));
    final borderCol = isSelected
        ? MonoRedTokens.accentRed
        : (isDark ? MonoRedTokens.border : Colors.black12);

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(MonoRedTokens.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MonoRedTokens.cardRadius),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MonoRedTokens.cardRadius),
            border: Border.all(
              color: borderCol,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? MonoRedTokens.accentRedSoft
                          : (isDark
                              ? MonoRedTokens.surfaceElevated
                              : biller.accentColor.withValues(alpha: 0.16)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      biller.icon,
                      size: 18,
                      color: isSelected
                          ? MonoRedTokens.accentRed
                          : (isDark
                              ? MonoRedTokens.textPrimary
                              : biller.accentColor),
                    ),
                  ),
                  if (isSelected)
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: MonoRedTokens.accentRed,
                    ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? MonoRedTokens.textPrimary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    subTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: isDark
                          ? MonoRedTokens.textSecondary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
