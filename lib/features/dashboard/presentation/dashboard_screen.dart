import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/widgets/app_wave_background.dart';
import 'package:demo_bank_app/core/widgets/persistent_bottom_nav_shell.dart';
import 'package:demo_bank_app/features/accounts/presentation/widgets/account_action_pin_sheet.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_failure.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/balance_breakdown_sheet.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/balance_card.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/banking_services_grid.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/dashboard_skeleton.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/promotions_banner_card.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/quick_transfer_contacts_row.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/recent_transactions_section.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_providers.dart';
import 'package:demo_bank_app/features/security/presentation/device_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  Future<void> _onRefresh(WidgetRef ref) async {
    await ref.read(accountsProvider.notifier).refresh();
    await ref.read(recentTransactionsProvider.notifier).refresh();
    ref.invalidate(monthlySummaryProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final profile = ref.watch(authControllerProvider).asData?.value.profile;
    final accountsAsync = ref.watch(accountsProvider);
    final selectedAccount = ref.watch(selectedAccountProvider);
    final transactionsAsync = ref.watch(recentTransactionsProvider);
    final isBalanceHidden = ref.watch(balanceHiddenProvider);
    final localeCode = ref.watch(localeProvider).languageCode;
    final unreadNotifs = ref.watch(unreadNotificationsCountProvider);
    final lastLogin = ref.watch(lastLoginInfoProvider).asData?.value;

    final fullName = (profile?.fullName ?? '').trim();
    final greeting = l10n.dashboardGreeting(fullName);
    final initial =
        fullName.isEmpty ? 'D' : fullName.characters.first.toUpperCase();
    final supabaseReady =
        ref.watch(supabaseInitStateProvider) is SupabaseInitReady;
    final avatarUrl = supabaseReady
        ? ref.watch(customerProfileProvider).asData?.value.avatarUrl
        : null;
    final hasShell = PersistentNavShellScope.hasShell(context);

    final dashboardBody = SafeArea(
      bottom: false,
      child: RefreshIndicator(
            onRefresh: () => _onRefresh(ref),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(18, 12, 18, hasShell ? 24 : 108),
              children: [
                // Header: Avatar + Greeting + Top-right action circle
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => context.push(AppRoutes.profile),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: isDark
                                  ? const Color(0xFF1B1C22)
                                  : colorScheme.primaryContainer,
                              backgroundImage:
                                  avatarUrl != null && avatarUrl.isNotEmpty
                                      ? NetworkImage(avatarUrl)
                                      : null,
                              child: (avatarUrl == null || avatarUrl.isEmpty)
                                  ? Text(
                                      initial,
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? Colors.white
                                            : colorScheme.onPrimaryContainer,
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.appTitle,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    greeting,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    l10n.personalInfoLink,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: isDark ? Colors.white54 : Colors.black54,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Material(
                      color: isDark
                          ? const Color(0xFF16171B)
                          : colorScheme.surfaceContainerHighest,
                      shape: CircleBorder(
                        side: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.09)
                              : colorScheme.outlineVariant,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: IconButton(
                        onPressed: () => context.push(AppRoutes.receiveQr),
                        tooltip: l10n.receiveQrTitle,
                        icon: Icon(
                          Icons.qr_code_2_rounded,
                          size: 20,
                          color: isDark ? Colors.white : colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Badge(
                      isLabelVisible: unreadNotifs > 0,
                      label: Text('$unreadNotifs'),
                      child: Material(
                        color: isDark
                            ? const Color(0xFF16171B)
                            : colorScheme.surfaceContainerHighest,
                        shape: CircleBorder(
                          side: BorderSide(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.09)
                                : colorScheme.outlineVariant,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: IconButton(
                          onPressed: () =>
                              context.push(AppRoutes.notifications),
                          tooltip: l10n.notificationsTitle,
                          icon: Icon(
                            Icons.notifications_none_rounded,
                            size: 22,
                            color: isDark ? Colors.white : colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (lastLogin != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GestureDetector(
                      onTap: () =>
                          context.push(AppRoutes.securityLoginActivity),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 13,
                            color: isDark ? Colors.white38 : Colors.black45,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              localeCode == 'km'
                                  ? 'ចូលចុងក្រោយ៖ ${DateFormat.MMMd(localeCode).add_jm().format(lastLogin.createdAt.toLocal())} • ${lastLogin.deviceName}'
                                  : 'Last login: ${DateFormat.MMMd(localeCode).add_jm().format(lastLogin.createdAt.toLocal())} • ${lastLogin.deviceName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isDark ? Colors.white38 : Colors.black45,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),

                // Unified Balance Overview section
                Row(
                  children: [
                    Text(
                      l10n.totalBalanceTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => context.push(AppRoutes.accounts),
                      tooltip: l10n.accountsTitle,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.credit_card_rounded,
                        color: colorScheme.onSurfaceVariant,
                        size: 20,
                      ),
                    ),
                    IconButton(
                      onPressed: () => context.push(AppRoutes.openAccount),
                      tooltip: l10n.openAccountTitle,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.add_rounded,
                        color: colorScheme.onSurfaceVariant,
                        size: 22,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Stacked pastel wallet card
                _buildAccountSection(
                  context: context,
                  ref: ref,
                  accountsAsync: accountsAsync,
                  selectedAccount: selectedAccount,
                  isBalanceHidden: isBalanceHidden,
                  localeCode: localeCode,
                  l10n: l10n,
                ),
                const SizedBox(height: 18),

                // 8 Banking Services Grid (Compact 4x2 Quick Actions + Rates/Points)
                const BankingServicesGrid(),
                const SizedBox(height: 18),

                // Quick Send / Favorite Contacts row (Cambodian Banking UX)
                const QuickTransferContactsRow(),
                const SizedBox(height: 18),

                // Promotions & Services Carousel Banner
                const PromotionsBannerCard(),
                const SizedBox(height: 26),

                // Recent Transactions header
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.recentTransactionsTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push(AppRoutes.history),
                      child: Text(l10n.seeAllTransactions),
                    ),
                    if (selectedAccount != null) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1D2429)
                              : colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          selectedAccount.currency.code,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),

                RecentTransactionsSection(
                  transactionsAsync: transactionsAsync,
                  activeAccountId: selectedAccount?.id,
                  localeCode: localeCode,
                  onRetry: () => ref
                      .read(recentTransactionsProvider.notifier)
                      .refresh(showLoading: true),
                ),
                const SizedBox(height: 18),

                Text(
                  l10n.demoDisclaimerBody,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );

    return Scaffold(
      backgroundColor: isDark && hasShell ? Colors.transparent : null,
      extendBody: !hasShell,
      bottomNavigationBar: hasShell
          ? null
          : FloatingBottomNavCapsule(
              activeTab: FloatingNavTab.home,
              onHomeTap: () {},
              onAnalyticsTap: () => context.push(AppRoutes.analytics),
              onKhqrTap: () => context.push(AppRoutes.scanQr),
              onTransferTap: () => context.push(AppRoutes.transfer),
              onSettingsTap: () => context.push(AppRoutes.settings),
            ),
      body: (!hasShell && isDark)
          ? AppWaveBackground(child: dashboardBody)
          : dashboardBody,
    );
  }

  Widget _buildAccountSection({
    required BuildContext context,
    required WidgetRef ref,
    required AsyncValue<List<BankAccount>> accountsAsync,
    required BankAccount? selectedAccount,
    required bool isBalanceHidden,
    required String localeCode,
    required AppLocalizations l10n,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return accountsAsync.when(
      loading: () => const BalanceCardSkeleton(),
      error: (_, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(Icons.error_outline, color: colorScheme.error, size: 32),
              const SizedBox(height: 8),
              Text(
                l10n.accountsLoadError,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => ref
                    .read(accountsProvider.notifier)
                    .refresh(showLoading: true),
                child: Text(l10n.retryButton),
              ),
            ],
          ),
        ),
      ),
      data: (accounts) {
        if (accounts.isEmpty || selectedAccount == null) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                l10n.noAccountsEmpty,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: BalanceCard(
            accounts: accounts,
            selectedAccount: selectedAccount,
            isBalanceHidden: isBalanceHidden,
            localeCode: localeCode,
            onSelectAccount: (accountId) =>
                ref.read(selectedAccountIdProvider.notifier).select(accountId),
            onToggleHidden: () async {
              if (!isBalanceHidden) {
                ref.read(balanceHiddenProvider.notifier).setHidden(true);
              } else {
                final isKm = localeCode == 'km';
                final ok = await AccountActionPinSheet.show(
                  context,
                  title: isKm ? 'ផ្ទៀងផ្ទាត់លេខកូដសម្ងាត់' : 'Verify PIN',
                  message: isKm
                      ? 'សូមបញ្ចូលលេខកូដសម្ងាត់ ៦ ខ្ទង់របស់អ្នកដើម្បីមើលសមតុល្យទឹកប្រាក់'
                      : 'Enter your 6-digit PIN to reveal your account balance',
                  onConfirmPin: (pin) async {
                    final valid = await ref
                        .read(authControllerProvider.notifier)
                        .verifyPin(pin);
                    if (!valid) {
                      throw const AccountFailure(AccountFailureCode.wrongPin);
                    }
                  },
                );
                if (ok == true) {
                  ref.read(balanceHiddenProvider.notifier).setHidden(false);
                }
              }
            },
            onTapCard: () async {
              if (isBalanceHidden) {
                final isKm = localeCode == 'km';
                final ok = await AccountActionPinSheet.show(
                  context,
                  title: isKm ? 'ផ្ទៀងផ្ទាត់លេខកូដសម្ងាត់' : 'Verify PIN',
                  message: isKm
                      ? 'សូមបញ្ចូលលេខកូដសម្ងាត់ ៦ ខ្ទង់ដើម្បីមើលព័ត៌មានលម្អិតអំពីសមតុល្យ'
                      : 'Enter your 6-digit PIN to view detailed balance breakdown',
                  onConfirmPin: (pin) async {
                    final valid = await ref
                        .read(authControllerProvider.notifier)
                        .verifyPin(pin);
                    if (!valid) {
                      throw const AccountFailure(AccountFailureCode.wrongPin);
                    }
                  },
                );
                if (ok != true) return;
                ref.read(balanceHiddenProvider.notifier).setHidden(false);
              }

              if (context.mounted) {
                BalanceBreakdownSheet.show(
                  context,
                  account: selectedAccount,
                  localeCode: localeCode,
                );
              }
            },
          ),
        );
      },
    );
  }
}
