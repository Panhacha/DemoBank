import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/exchange/presentation/exchange_rate_sheet.dart';
import 'package:demo_bank_app/features/rewards/presentation/rewards_sheet.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Clean, unified, eye-friendly 4x2 Quick Banking Services grid.
/// Employs a calm, minimalist aesthetic for a premium, non-cluttered feel.
class BankingServicesGrid extends StatelessWidget {
  const BankingServicesGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final monoIconColor = isDark ? Colors.white : Colors.black87;

    final primaryServices = [
      _ServiceItem(
        icon: Icons.swap_horiz_rounded,
        label: isKm ? 'ផ្ទេរប្រាក់' : 'Transfer',
        onTap: () => context.push(AppRoutes.transfer),
      ),
      _ServiceItem(
        icon: Icons.qr_code_scanner_rounded,
        label: isKm ? 'ស្កេន KHQR' : 'Scan QR',
        onTap: () => context.push(AppRoutes.scanQr),
      ),
      _ServiceItem(
        icon: Icons.receipt_long_rounded,
        label: isKm ? 'បង់ប្រាក់' : 'Pay Bills',
        onTap: () => context.push(AppRoutes.billPayment),
      ),
      _ServiceItem(
        icon: Icons.phone_android_rounded,
        label: isKm ? 'បញ្ចូលលុយ' : 'Top-Up',
        onTap: () => context.push(AppRoutes.phoneTopUp),
      ),
    ];

    final secondaryServices = [
      _ServiceItem(
        icon: Icons.credit_card_rounded,
        label: isKm ? 'ប័ណ្ណធនាគារ' : 'Cards',
        onTap: () => context.push(AppRoutes.cards),
      ),
      _ServiceItem(
        icon: Icons.savings_outlined,
        label: isKm ? 'គណនីសន្សំ' : 'Savings',
        onTap: () => context.push(AppRoutes.savings),
      ),
      _ServiceItem(
        icon: Icons.currency_exchange_rounded,
        label: isKm ? 'ប្តូរប្រាក់ (FX)' : 'Exchange',
        onTap: () => context.push(AppRoutes.currencyExchange),
      ),
      _ServiceItem(
        icon: Icons.flight_takeoff_rounded,
        label: isKm ? 'ផ្ទេរក្រៅប្រទេស' : 'SWIFT Wire',
        onTap: () => context.push(AppRoutes.internationalTransfer),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Services 4x2 Card with clean borders & calm aesthetic
        GlassContainer(
          borderRadius: 22,
          hasSheen: false,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          child: Column(
            children: [
              Row(
                children: primaryServices
                    .map((item) => Expanded(child: _CompactServiceTile(item: item)))
                    .toList(),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Divider(
                  height: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.05),
                ),
              ),
              Row(
                children: secondaryServices
                    .map((item) => Expanded(child: _CompactServiceTile(item: item)))
                    .toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Slim Quick Utilities Strip: Exchange Rate & Rewards Pill
        Row(
          children: [
            Expanded(
              flex: 3,
              child: InkWell(
                onTap: () => ExchangeRateSheet.show(context),
                borderRadius: BorderRadius.circular(14),
                child: GlassContainer(
                  borderRadius: 14,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.trending_up_rounded,
                        size: 16,
                        color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isKm ? '1 USD ≈ 4,050 ៛ (ទីផ្សារ)' : '1 USD ≈ 4,050 KHR',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.90)
                                : Colors.black87,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: InkWell(
                onTap: () => RewardsSheet.show(context),
                borderRadius: BorderRadius.circular(14),
                child: GlassContainer(
                  borderRadius: 14,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.stars_rounded,
                        size: 16,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          l10n.myPointsPill,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: monoIconColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ServiceItem {
  const _ServiceItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _CompactServiceTile extends StatelessWidget {
  const _CompactServiceTile({required this.item});

  final _ServiceItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final circleBg = isDark
        ? const Color(0xFF1B1C22)
        : const Color(0xFFF5F6F8);
    // Clean monochrome icon and subtle border
    final iconColor = isDark
        ? Colors.white
        : const Color(0xFF1F2937);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: circleBg,
                  border: Border.all(
                    color: borderColor,
                    width: 1.1,
                  ),
                ),
                child: Icon(
                  item.icon,
                  size: 22,
                  color: iconColor,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                item.label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.90)
                      : theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
