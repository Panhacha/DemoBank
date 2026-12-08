import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Glass card presenting the user's total balance across all accounts,
/// split cleanly into USD and KHR totals without fake currency conversions.
class TotalBalanceCard extends StatelessWidget {
  const TotalBalanceCard({
    super.key,
    required this.totals,
    required this.isBalanceHidden,
    required this.localeCode,
    required this.onToggleHidden,
  });

  final MultiCurrencyTotals totals;
  final bool isBalanceHidden;
  final String localeCode;
  final VoidCallback onToggleHidden;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final usdDisplay = isBalanceHidden
        ? '••••••'
        : totals.totalUsd.formatBanking(locale: localeCode);
    final khrDisplay = isBalanceHidden
        ? '••••••'
        : totals.totalKhr.formatBanking(locale: localeCode);

    final availUsdDisplay = isBalanceHidden
        ? '••••••'
        : totals.totalAvailableUsd.formatBanking(locale: localeCode);
    final availKhrDisplay = isBalanceHidden
        ? '••••••'
        : totals.totalAvailableKhr.formatBanking(locale: localeCode);

    final titleColor = isDark ? Colors.white70 : const Color(0xFF4A5568);
    final subColor = isDark ? Colors.white38 : const Color(0xFF718096);

    return GlassContainer(
      hasSheen: true,
      padding: const EdgeInsets.all(18),
      borderRadius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFF0F141A).withValues(alpha: 0.06),
                ),
                child: Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 18,
                  color: isDark ? Colors.white : const Color(0xFF0F141A),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.totalBalanceTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              IconButton(
                onPressed: onToggleHidden,
                visualDensity: VisualDensity.compact,
                tooltip: isBalanceHidden
                    ? l10n.showBalanceTooltip
                    : l10n.hideBalanceTooltip,
                icon: Icon(
                  isBalanceHidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                  color: isDark ? Colors.white70 : const Color(0xFF4A5568),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Side-by-side or stacked multi-currency cards
          LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 340;
              if (isCompact) {
                return Column(
                  children: [
                    _CurrencySummaryBox(
                      badge: 'USD',
                      badgeColor: const Color(0xFF10B981),
                      title: l10n.totalUsdLabel,
                      amountDisplay: usdDisplay,
                      availableLabel: l10n.availableBalanceLabel,
                      availableDisplay: availUsdDisplay,
                      isDark: isDark,
                      theme: theme,
                      titleColor: titleColor,
                      subColor: subColor,
                    ),
                    const SizedBox(height: 10),
                    _CurrencySummaryBox(
                      badge: 'KHR',
                      badgeColor: const Color(0xFF6366F1),
                      title: l10n.totalKhrLabel,
                      amountDisplay: khrDisplay,
                      availableLabel: l10n.availableBalanceLabel,
                      availableDisplay: availKhrDisplay,
                      isDark: isDark,
                      theme: theme,
                      titleColor: titleColor,
                      subColor: subColor,
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(
                    child: _CurrencySummaryBox(
                      badge: 'USD',
                      badgeColor: const Color(0xFF10B981),
                      title: l10n.totalUsdLabel,
                      amountDisplay: usdDisplay,
                      availableLabel: l10n.availableBalanceLabel,
                      availableDisplay: availUsdDisplay,
                      isDark: isDark,
                      theme: theme,
                      titleColor: titleColor,
                      subColor: subColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _CurrencySummaryBox(
                      badge: 'KHR',
                      badgeColor: const Color(0xFF6366F1),
                      title: l10n.totalKhrLabel,
                      amountDisplay: khrDisplay,
                      availableLabel: l10n.availableBalanceLabel,
                      availableDisplay: availKhrDisplay,
                      isDark: isDark,
                      theme: theme,
                      titleColor: titleColor,
                      subColor: subColor,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CurrencySummaryBox extends StatelessWidget {
  const _CurrencySummaryBox({
    required this.badge,
    required this.badgeColor,
    required this.title,
    required this.amountDisplay,
    required this.availableLabel,
    required this.availableDisplay,
    required this.isDark,
    required this.theme,
    required this.titleColor,
    required this.subColor,
  });

  final String badge;
  final Color badgeColor;
  final String title;
  final String amountDisplay;
  final String availableLabel;
  final String availableDisplay;
  final bool isDark;
  final ThemeData theme;
  final Color titleColor;
  final Color subColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            amountDisplay,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '$availableLabel: ',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: subColor,
                  fontSize: 10,
                ),
              ),
              Expanded(
                child: Text(
                  availableDisplay,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
