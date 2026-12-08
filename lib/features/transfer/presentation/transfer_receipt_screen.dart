import 'package:demo_bank_app/core/router/app_router.dart';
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
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final formattedDate =
        DateFormat.yMMMd(locale).add_jm().format(receipt.createdAt.toLocal());

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(l10n.receiptTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Center(
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? const Color(0xFF1E3A2F)
                        : colorScheme.primaryContainer,
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF34D399).withValues(alpha: 0.3)
                          : Colors.transparent,
                    ),
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 38,
                    color: isDark
                        ? const Color(0xFF34D399)
                        : colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                receipt.amount.format(locale: locale),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : colorScheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.receiptSubtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isDark ? Colors.white60 : colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF14171E) : colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : colorScheme.outlineVariant,
                  ),
                ),
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    _ReceiptRow(
                      label: l10n.receiptRecipientLabel,
                      value: receipt.recipientName,
                    ),
                    const SizedBox(height: 12),
                    _ReceiptRow(
                      label: l10n.receiptToAccountLabel,
                      value: receipt.formattedToAccountNo,
                    ),
                    const SizedBox(height: 12),
                    _ReceiptRow(
                      label: l10n.receiptFromAccountLabel,
                      value: receipt.formattedFromAccountNo,
                    ),
                    const SizedBox(height: 12),
                    _ReceiptRow(
                      label: l10n.receiptDateLabel,
                      value: formattedDate,
                    ),
                    const SizedBox(height: 12),
                    _ReceiptRow(
                      label: l10n.receiptReferenceLabel,
                      value: receipt.transactionId,
                      canCopy: true,
                    ),
                    if (receipt.note != null && receipt.note!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _ReceiptRow(
                        label: l10n.receiptNoteLabel,
                        value: receipt.note!,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _copySummary(context, l10n, locale),
                    icon: Icon(Icons.copy_outlined, size: 18, color: isDark ? Colors.white : null),
                    label: Text(l10n.copyReceiptButton),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _shareReceipt(l10n, locale),
                    icon: Icon(Icons.share_outlined, size: 18, color: isDark ? Colors.white : null),
                    label: Text(l10n.shareReceiptButton),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _downloadOrPrintPdf(context, l10n, locale),
                    icon: Icon(Icons.picture_as_pdf_outlined, size: 18, color: isDark ? Colors.white : null),
                    label: Text(l10n.downloadPdfReceipt),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => context.go(AppRoutes.home),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  backgroundColor: isDark ? Colors.white : null,
                  foregroundColor: isDark ? Colors.black : null,
                ),
                child: Text(
                  l10n.doneButton,
                  style: const TextStyle(fontWeight: FontWeight.w700),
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
  });

  final String label;
  final String value;
  final bool canCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark ? Colors.white60 : theme.colorScheme.onSurfaceVariant,
              fontSize: 12.5,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : theme.colorScheme.onSurface,
                    fontSize: 12.5,
                  ),
                ),
              ),
              if (canCopy) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: value));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Copied'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  child: Icon(
                    Icons.copy_rounded,
                    size: 14,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

