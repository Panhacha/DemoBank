import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class PaymentReceiptScreen extends ConsumerWidget {
  const PaymentReceiptScreen({
    super.key,
    required this.receipt,
  });

  final PaymentReceipt receipt;

  void _onDone(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    try {
      context.go(AppRoutes.home);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final localeCode = ref.watch(localeProvider).languageCode;

    final formattedAmount = receipt.amount.format(locale: localeCode);
    final formattedDate = DateFormat.yMMMMd(localeCode)
        .add_jm()
        .format(receipt.timestamp.toLocal());

    final title = receipt.isTopUp
        ? l10n.topUpSuccessTitle
        : l10n.billPaySuccessTitle;
    final subtitle = receipt.isTopUp
        ? l10n.topUpSuccessSubtitle
        : l10n.billPaySuccessSubtitle;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onDone(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(receipt.isTopUp ? l10n.phoneTopUpTitle : l10n.billPaymentTitle),
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            onPressed: () => _onDone(context),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Success circle icon
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : const Color(0xFF34D399).withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : Colors.transparent,
                          ),
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 40,
                          color: isDark ? Colors.white : const Color(0xFF34D399),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Amount display
                    Text(
                      formattedAmount,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Receipt info card
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            _ReceiptRow(
                              label: l10n.receiptReferenceLabel,
                              value: receipt.transactionId.length > 12
                                  ? '${receipt.transactionId.substring(0, 8)}...${receipt.transactionId.substring(receipt.transactionId.length - 4)}'
                                  : receipt.transactionId,
                              trailing: IconButton(
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: receipt.transactionId),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(l10n.idCopiedNotice),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const Divider(height: 16),
                            _ReceiptRow(
                              label: receipt.isTopUp
                                  ? l10n.selectOperatorLabel
                                  : l10n.selectBillerLabel,
                              value: receipt.billerName,
                            ),
                            const Divider(height: 16),
                            _ReceiptRow(
                              label: receipt.isTopUp
                                  ? l10n.phoneNumberLabel
                                  : l10n.billReferenceLabel,
                              value: receipt.reference,
                            ),
                            if (receipt.customerName != null &&
                                receipt.customerName!.trim().isNotEmpty) ...[
                              const Divider(height: 16),
                              _ReceiptRow(
                                label: localeCode == 'km'
                                    ? 'ឈ្មោះអតិថិជន'
                                    : 'Customer Name',
                                value: receipt.customerName!,
                              ),
                            ],
                            const Divider(height: 16),
                            _ReceiptRow(
                              label: localeCode == 'km' ? 'កម្រៃសេវា' : 'Fee',
                              value: (receipt.fee ??
                                      Money.fromMinorUnits(
                                        BigInt.zero,
                                        receipt.amount.currency,
                                      ))
                                  .format(locale: localeCode),
                            ),
                            const Divider(height: 16),
                            _ReceiptRow(
                              label: l10n.receiptDateLabel,
                              value: formattedDate,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Actions
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark ? Colors.white : theme.colorScheme.primary,
                        foregroundColor: isDark ? Colors.black : Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      onPressed: () => _onDone(context),
                      child: Text(
                        l10n.doneButton,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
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

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({
    required this.label,
    required this.value,
    this.trailing,
  });

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 4),
                  trailing!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

