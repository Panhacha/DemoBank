import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/widgets/apple_ui.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/history/utils/receipt_pdf_generator.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_receipt.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

class TransferReceiptScreen extends StatelessWidget {
  const TransferReceiptScreen({
    super.key,
    required this.receipt,
    this.onShare,
  });

  final TransferReceipt receipt;
  final Future<void> Function(String text)? onShare;

  String _buildSummaryText(AppLocalizations l10n, String locale) {
    final formattedDate =
        DateFormat.yMMMd(locale).add_jm().format(receipt.createdAt.toLocal());
    final lines = <String>[
      l10n.receiptTitle,
      '${l10n.amountLabel}: ${receipt.amount.format(locale: locale)}',
      '${l10n.receiptRecipientLabel}: ${receipt.recipientName}',
      '${l10n.receiptToAccountLabel}: ${receipt.formattedToAccountNo}',
      '${l10n.receiptFromAccountLabel}: ${receipt.formattedFromAccountNo}',
      '${l10n.receiptDateLabel}: $formattedDate',
      '${l10n.receiptReferenceLabel}: ${receipt.transactionId}',
    ];
    if (receipt.note != null && receipt.note!.isNotEmpty) {
      lines.add('${l10n.receiptNoteLabel}: ${receipt.note}');
    }
    return lines.join('\n');
  }

  Future<void> _copySummary(
    BuildContext context,
    AppLocalizations l10n,
    String locale,
  ) async {
    await Clipboard.setData(ClipboardData(text: _buildSummaryText(l10n, locale)));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.receiptCopiedNotice)));
  }

  Future<void> _shareReceipt(
    AppLocalizations l10n,
    String locale,
  ) async {
    final text = _buildSummaryText(l10n, locale);
    if (onShare != null) {
      await onShare!(text);
      return;
    }
    await SharePlus.instance.share(ShareParams(text: text));
  }

  Future<void> _downloadOrPrintPdf(
    BuildContext context,
    AppLocalizations l10n,
    String locale,
  ) async {
    try {
      final dummyTx = BankTransaction(
        id: receipt.transactionId,
        accountId: '',
        fromAccount: receipt.fromAccountNo,
        toAccount: receipt.toAccountNo,
        amount: receipt.amount,
        currency: receipt.amount.currency,
        type: TransactionType.transferOut,
        status: TransactionStatus.success,
        counterpartyName: receipt.recipientName,
        counterpartyAccount: receipt.toAccountNo,
        reference: receipt.transactionId,
        note: receipt.note,
        createdAt: receipt.createdAt,
      );
      await Printing.layoutPdf(
        name: 'receipt-${receipt.transactionId}.pdf',
        onLayout: (_) => ReceiptPdfGenerator.generateReceiptPdf(
          transaction: dummyTx,
          locale: locale,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not generate PDF: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final formattedDate =
        DateFormat.yMMMd(locale).add_jm().format(receipt.createdAt.toLocal());

    return Scaffold(
      backgroundColor: AppleColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        centerTitle: true,
        title: Text(
          l10n.receiptTitle,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Apple Wallet / Apple Pay confirmation medallion
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppleColors.green.withValues(alpha: 0.16),
                    border: Border.all(
                      color: AppleColors.green.withValues(alpha: 0.36),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppleColors.green.withValues(alpha: 0.22),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 38,
                    color: AppleColors.green,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                receipt.amount.format(locale: locale),
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.9,
                  color: isDark ? Colors.white : Colors.black,
                  fontFeatures: AppleColors.tabularNums,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                l10n.receiptSubtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppleColors.secondaryText(context),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // Apple Grouped Inset Details Card with crisp hairlines
              AppleGroupedCard(
                blur: isDark,
                borderRadius: 20,
                child: Column(
                  children: [
                    _ReceiptRow(
                      label: l10n.receiptRecipientLabel,
                      value: receipt.recipientName,
                      emphasizeValue: true,
                    ),
                    const AppleHairlineDivider(indent: 18, endIndent: 18),
                    _ReceiptRow(
                      label: l10n.receiptToAccountLabel,
                      value: receipt.formattedToAccountNo,
                    ),
                    const AppleHairlineDivider(indent: 18, endIndent: 18),
                    _ReceiptRow(
                      label: l10n.receiptFromAccountLabel,
                      value: receipt.formattedFromAccountNo,
                    ),
                    const AppleHairlineDivider(indent: 18, endIndent: 18),
                    _ReceiptRow(
                      label: l10n.receiptDateLabel,
                      value: formattedDate,
                    ),
                    const AppleHairlineDivider(indent: 18, endIndent: 18),
                    _ReceiptRow(
                      label: l10n.receiptReferenceLabel,
                      value: receipt.transactionId,
                      canCopy: true,
                    ),
                    if (receipt.note != null && receipt.note!.isNotEmpty) ...[
                      const AppleHairlineDivider(indent: 18, endIndent: 18),
                      _ReceiptRow(
                        label: l10n.receiptNoteLabel,
                        value: receipt.note!,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Apple Grouped Action Sheet Card (Copy / Share / Save PDF)
              AppleGroupedCard(
                blur: isDark,
                borderRadius: 18,
                child: Column(
                  children: [
                    _ReceiptActionTile(
                      icon: Icons.copy_rounded,
                      badgeColor: AppleColors.blue,
                      label: l10n.copyReceiptButton,
                      onTap: () => _copySummary(context, l10n, locale),
                    ),
                    const AppleHairlineDivider(indent: 58),
                    _ReceiptActionTile(
                      icon: Icons.ios_share_rounded,
                      badgeColor: AppleColors.green,
                      label: l10n.shareReceiptButton,
                      onTap: () => _shareReceipt(l10n, locale),
                    ),
                    const AppleHairlineDivider(indent: 58),
                    _ReceiptActionTile(
                      icon: Icons.picture_as_pdf_rounded,
                      badgeColor: AppleColors.orange,
                      label: l10n.downloadPdfReceipt,
                      onTap: () => _downloadOrPrintPdf(context, l10n, locale),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // High-contrast Apple Pill Done CTA
              FilledButton(
                onPressed: () => context.go(AppRoutes.home),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  shape: const StadiumBorder(),
                  backgroundColor: isDark ? Colors.white : Colors.black,
                  foregroundColor: isDark ? Colors.black : Colors.white,
                ),
                child: Text(
                  l10n.doneButton,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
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
    this.canCopy = false,
    this.emphasizeValue = false,
  });

  final String label;
  final String value;
  final bool canCopy;
  final bool emphasizeValue;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                color: AppleColors.secondaryText(context),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontWeight: emphasizeValue ? FontWeight.w700 : FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black,
                      fontSize: 13.5,
                      fontFeatures: AppleColors.tabularNums,
                    ),
                  ),
                ),
                if (canCopy) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: value));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Copied'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 15,
                        color: AppleColors.blue.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptActionTile extends StatelessWidget {
  const _ReceiptActionTile({
    required this.icon,
    required this.badgeColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color badgeColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            AppleIconBadge(icon: icon, color: badgeColor, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.35)
                  : Colors.black.withValues(alpha: 0.30),
            ),
          ],
        ),
      ),
    );
  }
}
