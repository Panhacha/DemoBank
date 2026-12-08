import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// Modal bottom sheet displaying the complete real balance breakdown (Actual Ledger,
/// Available, and On-Hold amounts) when the user taps on the Balance Card.
class BalanceBreakdownSheet extends StatelessWidget {
  const BalanceBreakdownSheet({
    super.key,
    required this.account,
    required this.localeCode,
  });

  final BankAccount account;
  final String localeCode;

  static Future<void> show(
    BuildContext context, {
    required BankAccount account,
    required String localeCode,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: isDark ? const Color(0xFF14171E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => BalanceBreakdownSheet(
        account: account,
        localeCode: localeCode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isKm = localeCode == 'km';

    final actualBalance = account.currentBalance;
    final availableBalance = account.effectiveAvailableBalance;
    final holdAmount = actualBalance.minorUnits > availableBalance.minorUnits
        ? actualBalance - availableBalance
        : Money.fromMinorUnits(BigInt.zero, account.currency);

    final actualDisplay = actualBalance.formatBanking(locale: localeCode);
    final availableDisplay = availableBalance.formatBanking(locale: localeCode);
    final holdDisplay = holdAmount.formatBanking(locale: localeCode);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header Title
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 20,
                        color: isDark ? Colors.white : colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      isKm
                          ? 'ព័ត៌មានលម្អិតអំពីសមតុល្យ'
                          : 'Balance Details',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : null,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Icons.close_rounded,
                    color: isDark ? Colors.white70 : colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Mini Account Card Banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1B1E26)
                    : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : colorScheme.outlineVariant,
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : colorScheme.primary.withValues(alpha: 0.12),
                    child: Text(
                      account.currency.code,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.displayName,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: isDark ? Colors.white : null,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          account.formattedAccountNo,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white70 : colorScheme.onSurfaceVariant,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: account.accountNo));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.accountNumberCopied),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 16,
                        color: isDark ? Colors.white70 : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 1. សមតុល្យជាក់ស្ដែង (Actual / Ledger Balance)
            _BalanceItemTile(
              isDark: isDark,
              title: isKm ? 'សមតុល្យជាក់ស្ដែង (សរុប)' : 'Actual Balance (Ledger)',
              amount: actualDisplay,
              subtitle: isKm
                  ? 'ចំនួនទឹកប្រាក់សរុបជាក់ស្ដែងទាំងអស់នៅក្នុងគណនីរបស់អ្នក'
                  : 'Total actual ledger balance held in this account',
              icon: Icons.account_balance_rounded,
              iconColor: isDark ? Colors.white : colorScheme.primary,
              amountColor: isDark ? Colors.white : Colors.black,
            ),
            const SizedBox(height: 10),

            // 2. សមតុល្យអាចប្រើប្រាស់បាន (Available Balance)
            _BalanceItemTile(
              isDark: isDark,
              title: isKm ? 'សមតុល្យដែលអាចប្រើបាន' : 'Available Balance',
              amount: availableDisplay,
              subtitle: isKm
                  ? 'ទឹកប្រាក់ដែលអាចផ្ទេរ ដក ឬទូទាត់បានភ្លាមៗ'
                  : 'Funds ready for immediate transfer, withdrawal, or payments',
              icon: Icons.check_circle_outline_rounded,
              iconColor: const Color(0xFF10B981),
              amountColor: const Color(0xFF10B981),
            ),
            const SizedBox(height: 10),

            // 3. ទឹកប្រាក់កំពុងផ្អាក (On Hold / Blocked Amount)
            _BalanceItemTile(
              isDark: isDark,
              title: isKm ? 'ទឹកប្រាក់កំពុងផ្អាក (កក់ទុក)' : 'On-Hold / Reserved',
              amount: holdDisplay,
              subtitle: isKm
                  ? 'ទឹកប្រាក់ដែលត្រូវបានកក់ទុកបណ្ដោះអាសន្ន ឬរង់ចាំការកាត់'
                  : 'Temporary authorized or pending hold on your funds',
              icon: Icons.lock_clock_rounded,
              iconColor: Colors.amber,
              amountColor: Colors.amber,
            ),
            const SizedBox(height: 20),

            // Quick Actions: Transfer & History
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? Colors.white : null,
                      side: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.18)
                            : colorScheme.outlineVariant,
                      ),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () {
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      router.push(AppRoutes.transfer);
                    },
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: Text(
                      isKm ? 'ផ្ទេរប្រាក់' : 'Transfer',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? Colors.white : null,
                      side: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.18)
                            : colorScheme.outlineVariant,
                      ),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () {
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      router.push(AppRoutes.history);
                    },
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: Text(
                      isKm ? 'ប្រវត្តិប្រតិបត្តិការ' : 'History',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Done Button
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: isDark ? Colors.white : colorScheme.primary,
                foregroundColor: isDark ? Colors.black : Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                l10n.doneButton,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceItemTile extends StatelessWidget {
  const _BalanceItemTile({
    required this.isDark,
    required this.title,
    required this.amount,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.amountColor,
  });

  final bool isDark;
  final String title;
  final String amount;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color amountColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF191C24) : const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black12,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  amount,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: amountColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white38 : Colors.black45,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
