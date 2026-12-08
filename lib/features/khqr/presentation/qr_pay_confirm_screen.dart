import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:demo_bank_app/features/banking_suite/domain/mono_red_tokens.dart';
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

    return Scaffold(
      appBar: AppBar(title: Text(l10n.qrPayConfirmTitle)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF131722) : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : colorScheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark
                                  ? const Color(0xFF1E2638)
                                  : colorScheme.primaryContainer,
                            ),
                            child: Icon(
                              Icons.qr_code_2_rounded,
                              color: isDark ? Colors.white : colorScheme.onPrimaryContainer,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.args.recipient.ownerName,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : null,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${widget.args.recipient.formattedAccountNo} • ${widget.args.recipient.currency.code}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isDark
                                        ? Colors.white60
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Divider(
                        height: 1,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : colorScheme.outlineVariant,
                      ),
                      const SizedBox(height: 16),
                      Builder(
                        builder: (context) {
                          final allAccounts =
                              ref.watch(accountsProvider).asData?.value ?? const [];
                          final compatible = allAccounts
                              .where((a) =>
                                  a.currency == _activeFromAccount.currency &&
                                  a.accountNo != widget.args.recipient.accountNo)
                              .toList();
                          final canSwitch = compatible.length > 1;
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: !canSwitch
                                ? null
                                : () {
                                    final curIdx = compatible.indexWhere(
                                        (a) => a.id == _activeFromAccount.id);
                                    final nextIdx = curIdx < 0
                                        ? 0
                                        : (curIdx + 1) % compatible.length;
                                    setState(() {
                                      _activeFromAccount = compatible[nextIdx];
                                    });
                                  },
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  l10n.fromAccountLabel,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isDark
                                        ? Colors.white60
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${_activeFromAccount.formattedAccountNo} (${_activeFromAccount.balance.format(locale: locale)})',
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? Colors.white : null,
                                      ),
                                    ),
                                    if (canSwitch) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.swap_horiz_rounded,
                                        size: 16,
                                        color: colorScheme.primary,
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            locale == 'km'
                                ? 'កម្រៃសេវា (${widget.args.qrPayload.scheme.wireValue})'
                                : 'Fee (${widget.args.qrPayload.scheme.wireValue})',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: isDark
                                  ? Colors.white60
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            Money.fromMinorUnits(
                              BigInt.zero,
                              _activeFromAccount.currency,
                            ).format(locale: locale),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                if (fixedAmount != null) ...[
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F261E)
                          : colorScheme.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF34D399).withValues(alpha: 0.25)
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          fixedAmount.format(locale: locale),
                          style: theme.textTheme.headlineLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? const Color(0xFF34D399)
                                : colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.qrFixedAmountNote,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? Colors.white70
                                : colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  TextFormField(
                    controller: _amountController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    decoration: InputDecoration(
                      labelText: l10n.amountLabel,
                      prefixText: '${widget.args.fromAccount.currency.symbol} ',
                      prefixIcon: const Icon(Icons.payments_outlined),
                    ),
                    validator: (value) {
                      final raw = (value ?? '').trim();
                      if (raw.isEmpty) return l10n.validationInvalidAmount;
                      try {
                        final parsed = Money.parse(
                          raw,
                          widget.args.fromAccount.currency,
                        );
                        if (parsed.minorUnits <= BigInt.zero) {
                          return l10n.validationInvalidAmount;
                        }
                        return null;
                      } on FormatException {
                        return l10n.validationInvalidAmount;
                      }
                    },
                  ),
                ],
                const SizedBox(height: 16),

                TextFormField(
                  controller: _noteController,
                  maxLength: 140,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: l10n.noteLabel,
                    hintText: l10n.noteHint,
                    prefixIcon: const Icon(Icons.notes_outlined),
                  ),
                ),

                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF26151A) : colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFFF87171).withValues(alpha: 0.25)
                            : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: isDark ? const Color(0xFFF87171) : colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: isDark ? const Color(0xFFF87171) : colorScheme.onErrorContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),

                FilledButton(
                  onPressed: _isSubmitting ? null : _payNow,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        MonoRedTokens.buttonRadius,
                      ),
                    ),
                    backgroundColor: isDark ? MonoRedTokens.accentRed : null,
                    foregroundColor: isDark ? MonoRedTokens.onAccentRed : null,
                  ),
                  child: _isSubmitting
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isDark ? Colors.black : Colors.white,
                          ),
                        )
                      : Text(
                          l10n.qrPayButton,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.demoDisclaimerBody,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

