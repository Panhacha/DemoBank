import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/payments/presentation/bill_payment_screen.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class PaymentHubScreen extends StatelessWidget {
  const PaymentHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.paymentHubTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Hero banner
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: const Color(0xFFA8EDEA).withValues(alpha: 0.16),
                      child: const Icon(
                        Icons.payments_outlined,
                        size: 28,
                        color: Color(0xFFA8EDEA),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.paymentHubTitle,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.billPaymentSubtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: const Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              Text(
                l10n.servicesTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),

              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                childAspectRatio: 1.15,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: [
                  _ServiceTile(
                    title: l10n.serviceMobileTopUp,
                    icon: Icons.phone_android_rounded,
                    color: const Color(0xFF10B981),
                    onTap: () => context.push(AppRoutes.phoneTopUp),
                  ),
                  _ServiceTile(
                    title: l10n.serviceElectricity,
                    icon: Icons.bolt_rounded,
                    color: const Color(0xFF3B82F6),
                    onTap: () {
                      final edcBiller = Biller.utilityBillers.firstWhere(
                        (b) => b.id == 'edc',
                      );
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => BillPaymentScreen(initialBiller: edcBiller),
                        ),
                      );
                    },
                  ),
                  _ServiceTile(
                    title: l10n.serviceWater,
                    icon: Icons.water_drop_rounded,
                    color: const Color(0xFF06B6D4),
                    onTap: () {
                      final waterBiller = Biller.utilityBillers.firstWhere(
                        (b) => b.id == 'ppwsa',
                      );
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => BillPaymentScreen(initialBiller: waterBiller),
                        ),
                      );
                    },
                  ),
                  _ServiceTile(
                    title: l10n.serviceInternet,
                    icon: Icons.wifi_rounded,
                    color: const Color(0xFF8B5CF6),
                    onTap: () {
                      final netBiller = Biller.utilityBillers.firstWhere(
                        (b) => b.id == 'ezecom',
                      );
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => BillPaymentScreen(initialBiller: netBiller),
                        ),
                      );
                    },
                  ),
                  _ServiceTile(
                    title: l10n.accountsTitle,
                    icon: Icons.account_balance_rounded,
                    color: const Color(0xFFF59E0B),
                    onTap: () => context.push(AppRoutes.accounts),
                  ),
                  _ServiceTile(
                    title: l10n.openAccountTitle,
                    icon: Icons.add_card_rounded,
                    color: const Color(0xFFEC4899),
                    onTap: () => context.push(AppRoutes.openAccount),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: isDark
          ? const Color(0xFF141721).withValues(alpha: 0.8)
          : colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : colorScheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : color.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.transparent,
                  ),
                ),
                child: Icon(
                  icon,
                  color: isDark ? Colors.white : color,
                  size: 24,
                ),
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
