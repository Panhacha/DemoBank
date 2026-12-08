import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/dashboard_skeleton.dart';
import 'package:demo_bank_app/features/history/presentation/transaction_detail_screen.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class RecentTransactionsSection extends StatelessWidget {
  const RecentTransactionsSection({
    super.key,
    required this.transactionsAsync,
    required this.activeAccountId,
    required this.localeCode,
    required this.onRetry,
  });

  final AsyncValue<List<BankTransaction>> transactionsAsync;
  final String? activeAccountId;
  final String localeCode;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return transactionsAsync.when(
      loading: () => const TransactionsListSkeleton(),
      error: (_, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(Icons.error_outline, color: colorScheme.error, size: 32),
              const SizedBox(height: 8),
              Text(
                l10n.recentTransactionsError,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: onRetry,
                child: Text(l10n.retryButton),
              ),
            ],
          ),
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF141518).withValues(alpha: 0.88)
                  : colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 36,
                  color: isDark ? Colors.white70 : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.recentTransactionsEmpty,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark ? const Color(0xFF8E8E93) : colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        }

        final dateFormatter = DateFormat.yMMMd(localeCode).add_jm();

        return Column(
          children: List.generate(items.length, (index) {
            final tx = items[index];
            final isOutgoing = activeAccountId != null
                ? tx.isOutgoingFor(activeAccountId!)
                : !tx.isIncomingFor(activeAccountId);
            final amountSign = isOutgoing ? '-' : '+';
            final amountColor = tx.status == TransactionStatus.failed
                ? colorScheme.error
                : (isOutgoing
                    ? (isDark ? Colors.white : const Color(0xFFEF4444))
                    : const Color(0xFF34D399));
            final title = tx.effectiveCounterparty;
            final subtitle = (tx.note != null && tx.note!.trim().isNotEmpty)
                ? tx.note!.trim()
                : dateFormatter.format(tx.createdAt.toLocal());

            return Padding(
              padding: EdgeInsets.only(bottom: index < items.length - 1 ? 10 : 0),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => TransactionDetailScreen(
                          transaction: tx,
                          currentAccountId: activeAccountId,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF141518).withValues(alpha: 0.88)
                          : colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : colorScheme.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : colorScheme.surfaceContainerHighest,
                          child: Icon(
                            switch (tx.type) {
                              TransactionType.deposit =>
                                Icons.south_west_rounded,
                              TransactionType.transferIn =>
                                Icons.south_west_rounded,
                              TransactionType.transferOut =>
                                Icons.north_east_rounded,
                              TransactionType.transfer => isOutgoing
                                  ? Icons.north_east_rounded
                                  : Icons.south_west_rounded,
                              TransactionType.qrPayment =>
                                Icons.qr_code_2_rounded,
                              TransactionType.payment => Icons.payment_rounded,
                              TransactionType.fee => Icons.receipt_rounded,
                              TransactionType.withdraw =>
                                Icons.arrow_outward_rounded,
                              TransactionType.interest => Icons.percent_rounded,
                            },
                            size: 18,
                            color: isDark
                                ? Colors.white
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '$amountSign${tx.amount.format(locale: localeCode)}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: amountColor,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                            if (tx.status == TransactionStatus.failed)
                              Text(
                                l10n.txStatusFailed,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.error,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
