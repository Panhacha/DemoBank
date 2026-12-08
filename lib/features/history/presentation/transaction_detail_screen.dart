import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/history/utils/receipt_pdf_generator.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

class TransactionDetailScreen extends ConsumerWidget {
  const TransactionDetailScreen({
    super.key,
    required this.transaction,
    this.currentAccountId,
  });

  final BankTransaction transaction;
  final String? currentAccountId;

  Future<void> _shareReceiptText(BuildContext context, String text) async {
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: 'Demo Bank Transaction Receipt',
      ),
    );
  }

  Future<void> _printOrSavePdf(BuildContext context, String? locale) async {
    try {
      await Printing.layoutPdf(
        name: 'receipt-${transaction.id}.pdf',
        onLayout: (_) => ReceiptPdfGenerator.generateReceiptPdf(
          transaction: transaction,
          locale: locale,
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not generate PDF: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final localeCode = ref.watch(localeProvider).languageCode;

    final isIncoming = transaction.isIncomingFor(currentAccountId);
    final formattedAmount = transaction.amount.formatBanking();
    final displayAmount = isIncoming ? '+$formattedAmount' : '-$formattedAmount';
    final amountColor =
        isIncoming ? const Color(0xFF34D399) : Colors.white;

    final formattedDate = DateFormat.yMMMMd(localeCode)
        .add_jm()
        .format(transaction.createdAt.toLocal());

    final typeLabel = switch (transaction.type) {
      TransactionType.transfer => l10n.typeTransfer,
      TransactionType.transferIn => l10n.typeTransferIn,
      TransactionType.transferOut => l10n.typeTransferOut,
      TransactionType.qrPayment => l10n.typeQrPayment,
      TransactionType.deposit => l10n.typeDeposit,
      TransactionType.withdraw => l10n.typeWithdraw,
      TransactionType.payment => l10n.typePayment,
      TransactionType.fee => l10n.typeFee,
      TransactionType.interest => localeCode == 'km' ? 'ការប្រាក់សន្សំ' : 'Savings Interest',
    };

    final isSuccess = transaction.status == TransactionStatus.success;
    final isPending = transaction.status == TransactionStatus.pending;

    final statusText = switch (transaction.status) {
      TransactionStatus.success => l10n.statusSuccess,
      TransactionStatus.pending => l10n.statusPending,
      TransactionStatus.failed => l10n.statusFailed,
    };

    final statusColor = switch (transaction.status) {
      TransactionStatus.success => const Color(0xFF34D399),
      TransactionStatus.pending => const Color(0xFF60A5FA),
      TransactionStatus.failed => const Color(0xFFEF4444),
    };

    final shareSummary = '''
Demo Bank Receipt
Type: $typeLabel
Amount: $displayAmount
Status: $statusText
Counterparty: ${transaction.effectiveCounterparty}
Reference: ${transaction.reference ?? transaction.id}
Date: $formattedDate
Note: ${transaction.note ?? '-'}
''';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          l10n.transactionDetailTitle,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded, color: Colors.white),
            tooltip: l10n.shareReceiptText,
            onPressed: () => _shareReceiptText(context, shareSummary),
          ),
          IconButton(
            icon: const Icon(Icons.print_rounded, color: Colors.white),
            tooltip: l10n.downloadPdfReceipt,
            onPressed: () => _printOrSavePdf(context, localeCode),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Hero Frosted Status Card
                  GlassContainer(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor: statusColor.withValues(alpha: 0.16),
                          child: Icon(
                            isPending
                                ? Icons.hourglass_top_rounded
                                : (isSuccess
                                    ? (isIncoming
                                        ? Icons.south_west_rounded
                                        : Icons.north_east_rounded)
                                    : Icons.close_rounded),
                            size: 32,
                            color: statusColor,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          displayAmount,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: amountColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            statusText,
                            style: TextStyle(
                              color: statusColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Detail rows in GlassContainer
                  GlassContainer(
                    borderRadius: 20,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        _DetailRow(
                          label: l10n.transactionIdLabel,
                          value: transaction.id.length > 14
                              ? '${transaction.id.substring(0, 8)}...${transaction.id.substring(transaction.id.length - 4)}'
                              : transaction.id,
                          trailing: IconButton(
                            icon: const Icon(
                              Icons.copy_rounded,
                              size: 18,
                              color: Colors.white70,
                            ),
                            tooltip: l10n.copyIdTooltip,
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: transaction.id),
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
                        const Divider(color: Colors.white12, height: 18),
                        _DetailRow(
                          label: l10n.transactionTypeLabel,
                          value: typeLabel,
                        ),
                        const Divider(color: Colors.white12, height: 18),
                        _DetailRow(
                          label: l10n.counterpartyLabel,
                          value: transaction.effectiveCounterparty,
                        ),
                        if (transaction.counterpartyAccount != null) ...[
                          const Divider(color: Colors.white12, height: 18),
                          _DetailRow(
                            label: l10n.recipientAccount,
                            value: transaction.counterpartyAccount!,
                          ),
                        ],
                        if (transaction.reference != null &&
                            transaction.reference!.isNotEmpty) ...[
                          const Divider(color: Colors.white12, height: 18),
                          _DetailRow(
                            label: l10n.referenceLabel,
                            value: transaction.reference!,
                          ),
                        ],
                        const Divider(color: Colors.white12, height: 18),
                        _DetailRow(
                          label: l10n.transactionTimeLabel,
                          value: formattedDate,
                        ),
                        if (transaction.balanceAfter != null) ...[
                          const Divider(color: Colors.white12, height: 18),
                          _DetailRow(
                            label: l10n.balanceAfterLabel,
                            value: transaction.balanceAfter!.formatBanking(),
                          ),
                        ],
                        if (transaction.note != null &&
                            transaction.note!.trim().isNotEmpty) ...[
                          const Divider(color: Colors.white12, height: 18),
                          _DetailRow(
                            label: l10n.transactionNoteLabel,
                            value: transaction.note!.trim(),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Actions: Print PDF and Share Receipt
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _printOrSavePdf(context, localeCode),
                          icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                          label: Text(l10n.downloadPdfReceipt),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _shareReceiptText(context, shareSummary),
                          icon: const Icon(Icons.share_rounded, size: 18),
                          label: Text(l10n.shareReceiptText),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Done Button - White Stadium Pill
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      elevation: 0,
                    ),
                    child: Text(
                      l10n.doneButton,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.trailing,
  });

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.6),
              fontSize: 14,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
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
