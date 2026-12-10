import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/khqr/domain/khqr_codec.dart';
import 'package:demo_bank_app/features/khqr/presentation/khqr_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/transfer/domain/recipient_lookup.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_receipt.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_providers.dart';
import 'package:demo_bank_app/features/transfer/presentation/widgets/pin_confirm_sheet.dart';
import 'package:demo_bank_app/features/transfer/presentation/widgets/split_transfer_keypad.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class QrPayConfirmArgs {
  const QrPayConfirmArgs({
    required this.fromAccount,
    required this.recipient,
    required this.qrPayload,
  });

  final BankAccount fromAccount;
  final RecipientLookup recipient;
  final KhqrPayload qrPayload;
}

class QrPayConfirmScreen extends ConsumerStatefulWidget {
  const QrPayConfirmScreen({super.key, required this.args});

  final QrPayConfirmArgs args;

  @override
  ConsumerState<QrPayConfirmScreen> createState() =>
      _QrPayConfirmScreenState();
}

class _QrPayConfirmScreenState extends ConsumerState<QrPayConfirmScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  bool _isSubmitting = false;
  bool _hideBalance = false;
  String? _errorMessage;
  late BankAccount _activeFromAccount;

  @override
  void initState() {
    super.initState();
    _activeFromAccount = widget.args.fromAccount;
    final fixed = widget.args.qrPayload.amount;
    if (fixed != null) {
      _amountController.text = fixed.toDecimalString();
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Widget _buildQuickAmountChip(String amountVal, String label) {
    final isSelected = _amountController.text.trim() == amountVal;

    return ActionChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
        color: isSelected ? Colors.white : const Color(0xFF1F2937),
      ),
      backgroundColor:
          isSelected ? const Color(0xFF1E1B2E) : const Color(0xFFF3F2EF),
      side: BorderSide(
        color: isSelected ? const Color(0xFF1E1B2E) : const Color(0xFFE5E7EB),
      ),
      shape: const StadiumBorder(),
      onPressed: () {
        _amountController.value = TextEditingValue(
          text: amountVal,
          selection: TextSelection.collapsed(offset: amountVal.length),
        );
        _formKey.currentState?.validate();
        setState(() {});
      },
    );
  }

  Money? _resolveAmount() {
    final fixed = widget.args.qrPayload.amount;
    if (fixed != null) return fixed;
    try {
      final parsed = Money.parse(
        _amountController.text,
        _activeFromAccount.currency,
      );
      return parsed.minorUnits > BigInt.zero ? parsed : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _payNow() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final amount = _resolveAmount();
    if (amount == null) return;

    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final note = _noteController.text.trim().isEmpty
        ? null
        : _noteController.text.trim();

    setState(() => _errorMessage = null);

    final bioEnabled = await ref.read(secureStorageProvider).isBiometricEnabled();
    final suiteCurrency = SuiteCurrencyCode.fromMoneyCurrency(_activeFromAccount.currency);
    final majorVal = double.tryParse(amount.toDecimalString()) ?? 0.0;
    ref.read(khqrScannerStateProvider.notifier).setAuthorizing(
          KhqrPaymentDraftModel(
            sourceAccountId: _activeFromAccount.id,
            amount: majorVal,
            currency: suiteCurrency,
            feeAmount: 0.0,
            remark: note,
            authMethod:
                bioEnabled ? PaymentAuthMethod.biometric : PaymentAuthMethod.pin,
          ),
        );

    if (!mounted) return;
    final result = await PinConfirmSheet.show(
      context,
      formattedAmount: amount.format(locale: locale),
      onAuthorizePin: (pin) {
        final repo = ref.read(transferRepositoryProvider);
        if (widget.args.recipient.isInterbank) {
          return repo.transferInterbank(
            fromAccountId: _activeFromAccount.id,
            toBankCode: widget.args.recipient.bankCode!,
            toAccountNo: widget.args.recipient.accountNo,
            toName: widget.args.recipient.ownerName,
            amount: amount,
            note: note,
            pin: pin,
          );
        }
        return repo.transferFunds(
          fromAccountId: _activeFromAccount.id,
          toAccountNo: widget.args.recipient.accountNo,
          amount: amount,
          note: note,
          pin: pin,
          transactionType: 'qr_payment',
        );
      },
    );

    if (!mounted || result == null) return;

    switch (result) {
      case PinConfirmFailed(:final failure):
        final msg = failure.localizedMessage(l10n);
        ref.read(khqrScannerStateProvider.notifier).setError(
              code: KhqrErrorCode.insufficientBalance,
              messageKh: msg,
              messageEn: msg,
            );
        setState(() => _errorMessage = msg);
      case PinConfirmAuthorized(:final transactionId, :final verifiedPin):
        setState(() => _isSubmitting = true);
        try {
          final storage = ref.read(secureStorageProvider);
          if (await storage.isBiometricEnabled()) {
            await storage.write(kBiometricCachedPinKey, verifiedPin);
            ref.invalidate(biometricTransferReadyProvider);
          }

          ref.read(khqrScannerStateProvider.notifier).setSuccess(
                KhqrReceiptModel(
                  transactionId: transactionId,
                  referenceId: transactionId,
                  status: SuiteTxStatus.completed,
                  merchantName: widget.args.recipient.ownerName,
                  amount: SuiteMoneyAmount.fromMoney(amount, locale: locale),
                  fee: SuiteMoneyAmount.fromMoney(
                    Money.fromMinorUnits(BigInt.zero, _activeFromAccount.currency),
                    locale: locale,
                  ),
                  paidAt: DateTime.now(),
                ),
              );

          final isKm = locale == 'km';
          final notif = NotificationItem(
            id: 'notif-$transactionId',
            title: isKm ? 'ទូទាត់តាម KHQR ជោគជ័យ' : 'KHQR Payment Success',
            body: isKm
                ? 'អ្នកបានទូទាត់ប្រាក់ចំនួន ${amount.formatBanking(locale: locale)} ទៅកាន់ ${widget.args.recipient.ownerName} ជោគជ័យ។'
                : 'You successfully paid ${amount.formatBanking(locale: locale)} to ${widget.args.recipient.ownerName} via KHQR.',
            timestamp: DateTime.now(),
            isRead: false,
          );
          ref.read(notificationsProvider.notifier).addNotification(notif);

          await Future.wait([
            ref.read(accountsProvider.notifier).refresh(),
            ref.read(recentTransactionsProvider.notifier).refresh(),
          ]);

          if (!mounted) return;
          context.go(
            AppRoutes.transferReceipt,
            extra: TransferReceipt(
              transactionId: transactionId,
              fromAccountNo: _activeFromAccount.accountNo,
              toAccountNo: widget.args.recipient.accountNo,
              recipientName: widget.args.recipient.ownerName,
              amount: amount,
              createdAt: DateTime.now(),
              note: note,
            ),
          );
        } finally {
          if (mounted) {
            setState(() => _isSubmitting = false);
          }
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final fixedAmount = widget.args.qrPayload.amount;
    final isDark = theme.brightness == Brightness.dark;
    final isKm = locale == 'km';
    final initials = formatRecipientInitials(widget.args.recipient.ownerName);
    final isUsdSource = _activeFromAccount.currency == CurrencyCode.usd;

    final allAccounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final compatibleAccounts = allAccounts
        .where(
          (a) =>
              a.currency == _activeFromAccount.currency &&
              a.accountNo != widget.args.recipient.accountNo,
        )
        .toList();
    final pickerAccounts = compatibleAccounts.isNotEmpty
        ? compatibleAccounts
        : <BankAccount>[_activeFromAccount];

    return Scaffold(
      backgroundColor: isDark ? Colors.transparent : const Color(0xFF150F24),
      body: Container(
        decoration: isDark
            ? null
            : const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF140E24),
                    Color(0xFF23173D),
                    Color(0xFF150F24),
                  ],
                ),
              ),
        child: SafeArea(
          bottom: false,
          child: Form(
            key: _formKey,
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ─── TOP DARK AIRY HEADER, MERCHANT & FROM WALLET CARDS ───
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(18),
                                    onTap: () {
                                      if (context.canPop()) {
                                        context.pop();
                                      } else {
                                        context.go(AppRoutes.home);
                                      }
                                    },
                                    child: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.white.withValues(alpha: 0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.chevron_left_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      l10n.qrPayConfirmTitle,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.asset(
                                      'assets/images/bank_logo.png',
                                      width: 28,
                                      height: 28,
                                      errorBuilder: (_, _, _) => const SizedBox(
                                        width: 28,
                                        height: 28,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Card 1: Merchant Hero Card
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.28),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.14),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 50,
                                      height: 50,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF722F56),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.2),
                                          width: 1.2,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: initials.isNotEmpty
                                          ? Text(
                                              initials,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 18,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.qr_code_2_rounded,
                                              color: Colors.white,
                                              size: 24,
                                            ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            widget.args.recipient.ownerName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${widget.args.recipient.formattedAccountNo} • ${widget.args.recipient.currency.code}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF064E3B)
                                            .withValues(alpha: 0.65),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: const Color(0xFF34D399)
                                              .withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            widget.args.qrPayload.scheme
                                                .wireValue,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            '${isKm ? 'សេវា' : 'Fee'} ${Money.fromMinorUnits(BigInt.zero, _activeFromAccount.currency).format(locale: locale)}',
                                            style: const TextStyle(
                                              color: Color(0xFF34D399),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),

                              // Card 2: Source Wallet ("From Account")
                              InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: pickerAccounts.length > 1
                                    ? () => showSplitSourceAccountPicker(
                                          context: context,
                                          accounts: pickerAccounts,
                                          selectedAccount: _activeFromAccount,
                                          locale: locale,
                                          isKm: isKm,
                                          onSelected: (acc) => setState(() {
                                            _activeFromAccount = acc;
                                          }),
                                        )
                                    : null,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.14),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: (isUsdSource
                                                  ? const Color(0xFF38BDF8)
                                                  : const Color(0xFF34D399))
                                              .withValues(alpha: 0.18),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          _activeFromAccount.currency.code,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: isUsdSource
                                                ? const Color(0xFF38BDF8)
                                                : const Color(0xFF34D399),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              l10n.fromAccountLabel,
                                              style: const TextStyle(
                                                color: Colors.white60,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            Row(
                                              children: [
                                                Text(
                                                  _activeFromAccount
                                                      .formattedAccountNo,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                if (pickerAccounts.length > 1)
                                                  const Icon(
                                                    Icons
                                                        .arrow_drop_down_rounded,
                                                    color: Color(0xFFD99B26),
                                                    size: 18,
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        _hideBalance
                                            ? '••••••'
                                            : _activeFromAccount
                                                .effectiveAvailableBalance
                                                .format(locale: locale),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        onTap: () => setState(() {
                                          _hideBalance = !_hideBalance;
                                        }),
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: Icon(
                                            _hideBalance
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                            color: Colors.white70,
                                            size: 17,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // ─── BOTTOM PURE WHITE SHEET ───
                        Expanded(
                          child: Container(
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(28),
                              ),
                            ),
                            padding: EdgeInsets.fromLTRB(
                              16,
                              10,
                              16,
                              MediaQuery.paddingOf(context).bottom + 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                  child: Container(
                                    width: 36,
                                    height: 4,
                                    margin: const EdgeInsets.only(bottom: 12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE5E7EB),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                                if (fixedAmount != null) ...[
                                  // Locked Dynamic KHQR Amount Capsule
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 16,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFECFDF5),
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(
                                        color: const Color(0xFF10B981)
                                            .withValues(alpha: 0.45),
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const Icon(
                                              Icons.lock_outline_rounded,
                                              size: 18,
                                              color: Color(0xFF047857),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              fixedAmount.format(locale: locale),
                                              style: const TextStyle(
                                                fontSize: 28,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF065F46),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          l10n.qrFixedAmountNote,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: Color(0xFF047857),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ] else ...[
                                  // Open Amount Pill Capsule matching TransferScreen
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF6F5F2),
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(
                                        color: const Color(0xFFD1D5DB),
                                        width: 1.0,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const SizedBox(width: 28),
                                        Expanded(
                                          child: TextFormField(
                                            controller: _amountController,
                                            onChanged: (_) => setState(() {}),
                                            keyboardType: TextInputType.none,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Color(0xFF111827),
                                              fontSize: 23,
                                              fontWeight: FontWeight.w800,
                                            ),
                                            inputFormatters: [
                                              FilteringTextInputFormatter.allow(
                                                RegExp(r'^\d*\.?\d{0,2}'),
                                              ),
                                            ],
                                            decoration: InputDecoration(
                                              isDense: true,
                                              hintText:
                                                  '0 ${_activeFromAccount.currency.symbol}',
                                              hintStyle: const TextStyle(
                                                color: Color(0xFF9CA3AF),
                                                fontSize: 23,
                                                fontWeight: FontWeight.w700,
                                              ),
                                              suffixText: _amountController
                                                      .text.isEmpty
                                                  ? null
                                                  : ' ${_activeFromAccount.currency.symbol}',
                                              suffixStyle: const TextStyle(
                                                color: Color(0xFF111827),
                                                fontSize: 20,
                                                fontWeight: FontWeight.w800,
                                              ),
                                              filled: false,
                                              border: InputBorder.none,
                                              enabledBorder: InputBorder.none,
                                              focusedBorder: InputBorder.none,
                                              errorBorder: InputBorder.none,
                                              focusedErrorBorder:
                                                  InputBorder.none,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 8,
                                              ),
                                            ),
                                            validator: (value) {
                                              final raw = (value ?? '').trim();
                                              if (raw.isEmpty) {
                                                return l10n
                                                    .validationInvalidAmount;
                                              }
                                              try {
                                                final parsed = Money.parse(
                                                  raw,
                                                  _activeFromAccount.currency,
                                                );
                                                if (parsed.minorUnits <=
                                                    BigInt.zero) {
                                                  return l10n
                                                      .validationInvalidAmount;
                                                }
                                                return null;
                                              } on FormatException {
                                                return l10n
                                                    .validationInvalidAmount;
                                              }
                                            },
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE5E7EB),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            _activeFromAccount.currency.code,
                                            style: const TextStyle(
                                              color: Color(0xFF374151),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),

                                  // Quick Amount Presets
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        if (_activeFromAccount.currency ==
                                            CurrencyCode.usd) ...[
                                          _buildQuickAmountChip('10', '\$10'),
                                          const SizedBox(width: 6),
                                          _buildQuickAmountChip('20', '\$20'),
                                          const SizedBox(width: 6),
                                          _buildQuickAmountChip('50', '\$50'),
                                          const SizedBox(width: 6),
                                          _buildQuickAmountChip('100', '\$100'),
                                          const SizedBox(width: 6),
                                        ] else ...[
                                          _buildQuickAmountChip(
                                            '20000',
                                            '20,000 ៛',
                                          ),
                                          const SizedBox(width: 6),
                                          _buildQuickAmountChip(
                                            '40000',
                                            '40,000 ៛',
                                          ),
                                          const SizedBox(width: 6),
                                          _buildQuickAmountChip(
                                            '100000',
                                            '100,000 ៛',
                                          ),
                                          const SizedBox(width: 6),
                                          _buildQuickAmountChip(
                                            '200000',
                                            '200,000 ៛',
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        _buildQuickAmountChip(
                                          _activeFromAccount
                                              .effectiveAvailableBalance
                                              .toDecimalString(),
                                          isKm ? 'ទាំងអស់' : 'All',
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),

                                // Compact Note Pill
                                TextFormField(
                                  controller: _noteController,
                                  maxLength: 140,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  style: const TextStyle(
                                    color: Color(0xFF111827),
                                    fontSize: 13.5,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: l10n.noteLabel,
                                    hintText: l10n.noteHint,
                                    counterText: '',
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    labelStyle: const TextStyle(
                                      color: Color(0xFF6B7280),
                                      fontSize: 13,
                                    ),
                                    hintStyle: const TextStyle(
                                      color: Color(0xFF9CA3AF),
                                      fontSize: 13,
                                    ),
                                    filled: true,
                                    fillColor: const Color(0xFFF5F4F1),
                                    prefixIcon: const Icon(
                                      Icons.notes_outlined,
                                      color: Color(0xFF6B7280),
                                      size: 18,
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFE5E7EB),
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: const BorderSide(
                                        color: Color(0xFF1E1B2E),
                                      ),
                                    ),
                                  ),
                                ),

                                if (_errorMessage != null) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: colorScheme.errorContainer,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.error_outline,
                                          size: 18,
                                          color: colorScheme.onErrorContainer,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _errorMessage!,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color:
                                                  colorScheme.onErrorContainer,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],

                                if (fixedAmount == null) ...[
                                  const SizedBox(height: 10),
                                  SplitNumericKeypad(
                                    currency: _activeFromAccount.currency,
                                    onKeyPressed: (key) {
                                      applySplitKeypadInput(
                                        controller: _amountController,
                                        key: key,
                                        currency: _activeFromAccount.currency,
                                      );
                                      setState(() {});
                                    },
                                  ),
                                ],

                                const Spacer(),
                                const SizedBox(height: 12),

                                // Full-width Deep Slate Pay Now CTA
                                FilledButton(
                                  onPressed: _isSubmitting ? null : _payNow,
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 16,
                                    ),
                                    shape: const StadiumBorder(),
                                    backgroundColor: const Color(0xFF1E1B2E),
                                    foregroundColor: Colors.white,
                                    disabledBackgroundColor:
                                        const Color(0xFFD6D3CD),
                                    disabledForegroundColor:
                                        const Color(0xFF78716C),
                                  ),
                                  child: _isSubmitting
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(
                                          l10n.qrPayButton,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                          ),
                                        ),
                                ),
                              ],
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
        ),
      ),
    );
  }
}

