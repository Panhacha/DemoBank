import 'dart:ui';

import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BalanceCard extends StatelessWidget {
  const BalanceCard({
    super.key,
    required this.accounts,
    required this.selectedAccount,
    required this.isBalanceHidden,
    required this.localeCode,
    required this.onSelectAccount,
    required this.onToggleHidden,
    this.onTapCard,
  });

  final List<BankAccount> accounts;
  final BankAccount selectedAccount;
  final bool isBalanceHidden;
  final String localeCode;
  final ValueChanged<String> onSelectAccount;
  final VoidCallback onToggleHidden;
  final VoidCallback? onTapCard;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final availableDisplay = isBalanceHidden
        ? '••••••'
        : selectedAccount.effectiveAvailableBalance.formatBanking(locale: localeCode);

    final currentDisplay = isBalanceHidden
        ? '••••••'
        : selectedAccount.currentBalance.formatBanking(locale: localeCode);

    final hasHold = selectedAccount.currentBalance.minorUnits >
        selectedAccount.effectiveAvailableBalance.minorUnits;

    final inkColor = isDark ? Colors.white : const Color(0xFF0F141A);
    final mutedInkColor = isDark ? const Color(0xFF9E9EA7) : const Color(0xFF364152);

    return SizedBox(
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Subtle stacked back-card deck shadow peeking underneath.
          Positioned(
            left: 16,
            right: 16,
            bottom: -10,
            height: 36,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: isDark ? const Color(0xFF1E2026) : const Color(0xFF7B61FF),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.transparent,
                ),
                gradient: isDark
                    ? null
                    : const LinearGradient(
                        colors: [Color(0xFF5A65EA), Color(0xFF7B61FF)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              color: isDark ? const Color(0xFF15161A).withValues(alpha: 0.85) : null,
              gradient: isDark
                  ? RadialGradient(
                      center: const Alignment(0.85, -0.85),
                      radius: 1.25,
                      colors: [
                        Colors.white.withValues(alpha: 0.16),
                        const Color(0xFF15161A),
                        const Color(0xFF0E0F12),
                      ],
                    )
                  : const LinearGradient(
                      colors: [
                        Color(0xFFC5F8FF),
                        Color(0xFFAADFFF),
                        Color(0xFF9387FF),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.transparent,
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.5)
                      : const Color(0xFF8C7DFF).withValues(alpha: 0.28),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: onTapCard,
                    child: Stack(
                      children: [
                    // Soft translucent sheen circles matching card artwork.
                    Positioned(
                      right: -28,
                      top: -36,
                      child: Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: isDark ? 0.06 : 0.16),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 60,
                      bottom: -48,
                      child: Container(
                        width: 160,
                        height: 160,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: isDark ? 0.04 : 0.12),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        l10n.availableBalanceLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            theme.textTheme.labelLarge?.copyWith(
                                          color: mutedInkColor,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      onPressed: onToggleHidden,
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      tooltip: isBalanceHidden
                                          ? l10n.showBalanceTooltip
                                          : l10n.hideBalanceTooltip,
                                      icon: Icon(
                                        isBalanceHidden
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        size: 19,
                                        color: mutedInkColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const _DualCircleEmblem(),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            availableDisplay,
                            style: theme.textTheme.headlineLarge?.copyWith(
                              color: inkColor,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                '${l10n.currentBalanceLabel}: ',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: mutedInkColor,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                currentDisplay,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: inkColor,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              if (hasHold)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    isBalanceHidden
                                        ? (localeCode == 'km'
                                            ? 'កំពុងផ្អាក: ••••••'
                                            : 'On hold: ••••••')
                                        : l10n.holdBalanceNotice(
                                            (selectedAccount.currentBalance -
                                                    selectedAccount
                                                        .effectiveAvailableBalance)
                                                .formatBanking(locale: localeCode),
                                          ),
                                    style: const TextStyle(
                                      color: Colors.amber,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () async {
                                    await Clipboard.setData(
                                      ClipboardData(
                                        text: selectedAccount.accountNo,
                                      ),
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(l10n.accountNumberCopied),
                                        ),
                                      );
                                    }
                                  },
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 4),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            l10n.accountNumberLabel(
                                              selectedAccount.formattedAccountNo,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              color: inkColor,
                                              fontWeight: FontWeight.w600,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          Icons.copy_outlined,
                                          size: 15,
                                          color: mutedInkColor,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Wrap(
                                spacing: 6,
                                children: accounts.map((account) {
                                  final selected =
                                      account.id == selectedAccount.id;
                                  return ChoiceChip(
                                    label: Text(account.currency.code),
                                    selected: selected,
                                    showCheckmark: false,
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    onSelected: (_) =>
                                        onSelectAccount(account.id),
                                    backgroundColor: isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : Colors.white.withValues(alpha: 0.35),
                                    selectedColor: isDark ? Colors.white : inkColor,
                                    labelStyle: TextStyle(
                                      color: selected
                                          ? (isDark ? Colors.black : Colors.white)
                                          : (isDark ? Colors.white : inkColor),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                    side: BorderSide(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.1)
                                          : Colors.transparent,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
        ],
      ),
    );
  }
}

class _DualCircleEmblem extends StatelessWidget {
  const _DualCircleEmblem();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 42,
      height: 26,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 1,
            child: Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFEB001B),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 1,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFF79E1B).withValues(alpha: 0.9),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
