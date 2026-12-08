import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/transaction_alert_rules.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Interactive receipt & alert details bottom sheet for payment/failed alerts.
class TransactionAlertReceiptSheet extends StatelessWidget {
  const TransactionAlertReceiptSheet({
    super.key,
    required this.item,
    required this.localeCode,
  });

  final NotificationItem item;
  final String localeCode;

  static Future<void> show(
    BuildContext context, {
    required NotificationItem item,
    required String localeCode,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF14171E) : null,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => TransactionAlertReceiptSheet(
        item: item,
        localeCode: localeCode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isKm = localeCode == 'km';
    final isFailed = item.type == 'payment_failed' ||
        item.type == 'scheduled_transfer_failed';
    final accent =
        isFailed ? const Color(0xFFEF4444) : const Color(0xFF10B981);

    final amount = item.params['amount_formatted']?.toString();
    final party = (item.params['merchant'] ??
            item.params['biller_name'] ??
            item.params['counterparty'])
        ?.toString();
    final paymentKind = item.params['payment_kind']?.toString();
    final accountLast4 = item.params['account_last4']?.toString();
    final reference = item.params['reference']?.toString();
    final rawReason = item.params['reason']?.toString();
    final timeStr =
        DateFormat.yMMMd(localeCode).add_jm().format(item.createdAt.toLocal());

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: accent.withValues(alpha: 0.16),
                  child: Icon(
                    isFailed
                        ? Icons.error_outline_rounded
                        : Icons.receipt_long_rounded,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.localizedTitle(localeCode: localeCode),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        timeStr,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (amount != null && amount.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  amount,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (party != null && party.isNotEmpty)
              _DetailRow(
                label: isKm ? 'ឈ្មួញ / អ្នកទទួល' : 'Merchant / Party',
                value: party,
              ),
            if (paymentKind != null && paymentKind.isNotEmpty)
              _DetailRow(
                label: isKm ? 'ប្រភេទទូទាត់' : 'Payment Type',
                value: TransactionAlertRules.localizePaymentKind(
                  paymentKind,
                  isKm: isKm,
                ),
              ),
            if (accountLast4 != null && accountLast4.isNotEmpty)
              _DetailRow(
                label: isKm ? 'គណនី' : 'Account',
                value: '•••• $accountLast4',
              ),
            if (reference != null && reference.isNotEmpty)
              _DetailRow(
                label: isKm ? 'លេខយោង' : 'Reference',
                value: reference,
              ),
            if (isFailed && rawReason != null && rawReason.isNotEmpty)
              _DetailRow(
                label: isKm ? 'មូលហេតុ' : 'Reason',
                value: TransactionAlertRules.localizeFailureReason(
                  rawReason,
                  isKm: isKm,
                ),
                valueColor: const Color(0xFFEF4444),
              ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(isKm ? 'បិទ' : 'Close'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      final router = GoRouter.maybeOf(context);
                      Navigator.of(context).pop();
                      router?.push(AppRoutes.history);
                    },
                    child: Text(isKm ? 'មើលប្រវត្តិ' : 'View History'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

