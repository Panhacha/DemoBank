import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';
import 'package:demo_bank_app/features/savings/domain/savings_account_summary.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/presentation/auto_save_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class SavingsHomeScreen extends ConsumerWidget {
  const SavingsHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final savingsAsync = ref.watch(savingsAccountsProvider);
    final goals = ref.watch(savingsGoalsProvider).asData?.value ?? const [];
    final activeGoalsCount = goals.where((g) => !g.isCancelled).length;
    final autoRules = ref.watch(autoSaveRulesProvider).asData?.value ?? const [];
    final activeAutoRulesCount =
        autoRules.where((r) => r.status == AutoSaveStatus.active).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'គណនីសន្សំ' : 'Savings Accounts'),
        actions: [
          IconButton(
            tooltip: isKm ? 'បើកគណនីសន្សំថ្មី' : 'Open Savings Account',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.push(AppRoutes.openSavings),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.read(savingsAccountsProvider.notifier).refresh(),
          child: savingsAsync.when(
            loading: () => const _SavingsLoadingState(),
            error: (err, _) {
              final isOffline = err is SavingsFailure &&
                  err.code == SavingsFailureCode.network;
              final message = err is SavingsFailure
                  ? err.localizedMessage(isKm: isKm)
                  : (isKm
                      ? 'មិនអាចទាញយកទិន្នន័យគណនីសន្សំបានទេ។'
                      : 'Failed to load savings accounts.');
              return _SavingsErrorState(
                isOffline: isOffline,
                message: message,
                isKm: isKm,
                onRetry: () => ref
                    .read(savingsAccountsProvider.notifier)
                    .refresh(showLoading: true),
              );
            },
            data: (accounts) {
              if (accounts.isEmpty) {
                return _SavingsEmptyState(
                  isKm: isKm,
                  onOpenAccount: () => context.push(AppRoutes.openSavings),
                );
              }

              BigInt totalUsdMinor = BigInt.zero;
              BigInt totalKhrMinor = BigInt.zero;
              BigInt accruedUsdMinor = BigInt.zero;
              BigInt accruedKhrMinor = BigInt.zero;

              for (final item in accounts) {
                if (item.account.currency == CurrencyCode.usd) {
                  totalUsdMinor += item.account.balance.minorUnits;
                  accruedUsdMinor += item.accruedInterest.minorUnits;
                } else {
                  totalKhrMinor += item.account.balance.minorUnits;
                  accruedKhrMinor += item.accruedInterest.minorUnits;
                }
              }

              final totalUsd = Money.fromMinorUnits(totalUsdMinor, CurrencyCode.usd);
              final totalKhr = Money.fromMinorUnits(totalKhrMinor, CurrencyCode.khr);
              final accruedUsd = Money.fromMinorUnits(accruedUsdMinor, CurrencyCode.usd);
              final accruedKhr = Money.fromMinorUnits(accruedKhrMinor, CurrencyCode.khr);

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                children: [
                  // Summary Card
                  GlassContainer(
                    borderRadius: 22,
                    hasSheen: true,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              isKm ? 'សមតុល្យសន្សំសរុប' : 'Total Savings',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: isDark ? Colors.white70 : Colors.black54,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.1)
                                    : Colors.black.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                isKm ? 'អត្រាសាកល្បង (DEMO)' : 'DEMO RATES',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white70 : Colors.black54,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (totalUsdMinor > BigInt.zero || totalKhrMinor == BigInt.zero)
                          Text(
                            totalUsd.formatBanking(locale: locale),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : Colors.black,
                            ),
                          ),
                        if (totalKhrMinor > BigInt.zero) ...[
                          const SizedBox(height: 4),
                          Text(
                            totalKhr.formatBanking(locale: locale),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Divider(
                          height: 1,
                          color: isDark ? Colors.white12 : Colors.black12,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(
                              Icons.percent_rounded,
                              size: 14,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                isKm
                                    ? 'ការប្រាក់បង្គរខែនេះ៖ ${accruedUsd.formatBanking(locale: locale)}${accruedKhrMinor > BigInt.zero ? ' • ${accruedKhr.formatBanking(locale: locale)}' : ''}'
                                    : 'Accrued this month: ${accruedUsd.formatBanking(locale: locale)}${accruedKhrMinor > BigInt.zero ? ' • ${accruedKhr.formatBanking(locale: locale)}' : ''}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isDark ? Colors.white70 : Colors.black54,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Compact 2x2 Financial Management Hub Grid (Phases 2-5)
                  GlassContainer(
                    borderRadius: 20,
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _HubTile(
                                icon: Icons.flag_outlined,
                                title: isKm ? 'គោលដៅសន្សំ' : 'Goals',
                                subtitle: activeGoalsCount > 0
                                    ? (isKm
                                        ? '$activeGoalsCount គោលដៅ'
                                        : '$activeGoalsCount active')
                                    : (isKm ? 'បង្កើតគោលដៅ' : 'Set targets'),
                                onTap: () => context.push(AppRoutes.savingsGoals),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _HubTile(
                                icon: Icons.autorenew_rounded,
                                title: isKm ? 'សន្សំស្វ័យប្រវត្តិ' : 'Auto Save',
                                subtitle: activeAutoRulesCount > 0
                                    ? (isKm
                                        ? '$activeAutoRulesCount ក្បួន'
                                        : '$activeAutoRulesCount active')
                                    : (isKm ? 'Round-Up' : 'Round-Up'),
                                onTap: () => context.push(AppRoutes.autoSaveRules),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _HubTile(
                                icon: Icons.pie_chart_outline_rounded,
                                title: isKm ? 'ចំណូល-ចំណាយ' : 'Cashflow',
                                subtitle: isKm ? 'ប្រភេទ & ស្វែងរក' : 'Categories',
                                onTap: () => context.push(AppRoutes.spending),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _HubTile(
                                icon: Icons.account_balance_wallet_outlined,
                                title: isKm ? 'ថវិកាប្រចាំខែ' : 'Budgets',
                                subtitle: isKm ? '80%/100% ដាស់តឿន' : 'Limits & alerts',
                                onTap: () => context.push(AppRoutes.budgets),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isKm
                            ? 'គណនីសន្សំរបស់អ្នក (${accounts.length})'
                            : 'Your Savings Accounts (${accounts.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => context.push(AppRoutes.openSavings),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(isKm ? 'បើកថ្មី' : 'Open New'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  ...accounts.map(
                    (summary) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _SavingsAccountCard(
                        summary: summary,
                        locale: locale,
                        isKm: isKm,
                        onTap: () => context.push(
                          AppRoutes.savingsDetailPath(summary.account.id),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.03),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 16,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavingsAccountCard extends StatelessWidget {
  const _SavingsAccountCard({
    required this.summary,
    required this.locale,
    required this.isKm,
    required this.onTap,
  });

  final SavingsAccountSummary summary;
  final String locale;
  final bool isKm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: GlassContainer(
        borderRadius: 20,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.savings_outlined,
                    size: 19,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.account.nickname?.isNotEmpty == true
                            ? summary.account.nickname!
                            : summary.product.localizedName(isKm: isKm),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${summary.product.localizedName(isKm: isKm)} • ${summary.account.formattedAccountNo}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark ? Colors.white60 : Colors.black54,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '${summary.product.aprDisplay} APR',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isKm ? 'សមតុល្យបច្ចុប្បន្ន' : 'Current Balance',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summary.account.balance.formatBanking(locale: locale),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      isKm ? 'ការប្រាក់បង្គរខែនេះ' : 'Accrued Interest',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '+${summary.accruedInterest.formatBanking(locale: locale)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF10B981),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (summary.isBelowMinBalance) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFE11D48).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFE11D48).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: Color(0xFFE11D48),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        isKm
                            ? 'សមតុល្យទាបជាងអប្បបរមា (${summary.product.minBalance.formatBanking(locale: locale)})'
                            : 'Below minimum balance (${summary.product.minBalance.formatBanking(locale: locale)})',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFE11D48),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SavingsLoadingState extends StatelessWidget {
  const _SavingsLoadingState();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: List.generate(
        3,
        (_) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: GlassContainer(
            borderRadius: 20,
            height: 120,
            child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        ),
      ),
    );
  }
}

class _SavingsEmptyState extends StatelessWidget {
  const _SavingsEmptyState({
    required this.isKm,
    required this.onOpenAccount,
  });

  final bool isKm;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 48),
        Icon(
          Icons.savings_outlined,
          size: 64,
          color: isDark ? Colors.white38 : Colors.black38,
        ),
        const SizedBox(height: 16),
        Text(
          isKm ? 'មិនទាន់មានគណនីសន្សំទេ' : 'No Savings Accounts Yet',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          isKm
              ? 'បើកគណនីសន្សំសាកល្បងជា USD ឬ KHR ដើម្បីទទួលបានការប្រាក់ប្រចាំថ្ងៃ (Demo APR)។'
              : 'Open a demo USD or KHR savings account to earn daily simulated interest.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: onOpenAccount,
          style: FilledButton.styleFrom(
            backgroundColor: isDark ? Colors.white : theme.colorScheme.primary,
            foregroundColor: isDark ? Colors.black : Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: const StadiumBorder(),
          ),
          icon: const Icon(Icons.add_rounded),
          label: Text(
            isKm ? 'បើកគណនីសន្សំថ្មី' : 'Open Savings Account',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _SavingsErrorState extends StatelessWidget {
  const _SavingsErrorState({
    required this.isOffline,
    required this.message,
    required this.isKm,
    required this.onRetry,
  });

  final bool isOffline;
  final String message;
  final bool isKm;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isOffline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
              size: 48,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: onRetry,
              child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

