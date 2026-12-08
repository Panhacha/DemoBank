import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/savings/domain/savings_account_summary.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class SavingsAccountDetailScreen extends ConsumerStatefulWidget {
  const SavingsAccountDetailScreen({
    super.key,
    required this.accountId,
  });

  final String accountId;

  @override
  ConsumerState<SavingsAccountDetailScreen> createState() =>
      _SavingsAccountDetailScreenState();
}

class _SavingsAccountDetailScreenState
    extends ConsumerState<SavingsAccountDetailScreen> {
  bool _isSimulating = false;

  Future<void> _refreshAll() async {
    ref.invalidate(savingsAccountDetailProvider(widget.accountId));
    ref.invalidate(savingsInterestHistoryProvider(widget.accountId));
    await Future.wait([
      ref.read(savingsAccountsProvider.notifier).refresh(),
      ref.read(accountsProvider.notifier).refresh(),
    ]);
  }

  /// DEMO-ONLY: triggers `simulate_savings_interest` RPC (30 days of integer accrual + payout).
  Future<void> _simulateInterestPayout(SavingsAccountSummary summary) async {
    if (_isSimulating) return;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    setState(() => _isSimulating = true);
    try {
      final result = await ref
          .read(savingsRepositoryProvider)
          .simulateDemoInterestPayout(
            accountId: summary.account.id,
            currency: summary.account.currency,
            days: 30,
          );

      if (!mounted) return;
      if (result.credited.minorUnits > BigInt.zero) {
        ref.read(notificationsProvider.notifier).addNotification(
              NotificationItem(
                id: 'notif-int-${result.reference}',
                title: isKm
                    ? 'ទទួលបានការប្រាក់សន្សំ (Demo)'
                    : 'Savings Interest Credited (Demo)',
                body: isKm
                    ? '+${result.credited.formatBanking(locale: locale)} ចូលគណនី ${summary.account.formattedAccountNo}'
                    : '+${result.credited.formatBanking(locale: locale)} credited to ${summary.account.formattedAccountNo}',
                timestamp: DateTime.now(),
                isRead: false,
              ),
            );
      }

      await _refreshAll();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text(
              isKm
                  ? 'ទូទាត់ការប្រាក់ Demo 30 ថ្ងៃ៖ +${result.credited.formatBanking(locale: locale)}'
                  : 'Demo 30-day interest credited: +${result.credited.formatBanking(locale: locale)}',
            ),
          ),
        );
    } on SavingsFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(e.localizedMessage(isKm: isKm))),
        );
    } finally {
      if (mounted) setState(() => _isSimulating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final detailAsync = ref.watch(savingsAccountDetailProvider(widget.accountId));
    final historyAsync =
        ref.watch(savingsInterestHistoryProvider(widget.accountId));

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'ព័ត៌មានគណនីសន្សំ' : 'Savings Detail'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refreshAll,
          child: detailAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) {
              final isOffline = err is SavingsFailure &&
                  err.code == SavingsFailureCode.network;
              final msg = err is SavingsFailure
                  ? err.localizedMessage(isKm: isKm)
                  : (isKm
                      ? 'មិនអាចផ្ទុកព័ត៌មានគណនីសន្សំបានទេ។'
                      : 'Failed to load savings account.');
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOffline
                            ? Icons.wifi_off_rounded
                            : Icons.error_outline_rounded,
                        size: 48,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(height: 12),
                      Text(msg, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: _refreshAll,
                        child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
                      ),
                    ],
                  ),
                ),
              );
            },
            data: (summary) {
              if (summary == null) {
                return Center(
                  child: Text(
                    isKm
                        ? 'រកមិនឃើញគណនីសន្សំនេះទេ។'
                        : 'Savings account not found.',
                  ),
                );
              }

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                children: [
                  // Hero Balance & APR Card
                  GlassContainer(
                    borderRadius: 22,
                    hasSheen: true,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                summary.account.nickname?.isNotEmpty == true
                                    ? summary.account.nickname!
                                    : summary.product.localizedName(isKm: isKm),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${summary.product.aprDisplay} APR',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              '${summary.product.localizedName(isKm: isKm)} • ${summary.account.formattedAccountNo}',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () {
                                Clipboard.setData(
                                  ClipboardData(text: summary.account.accountNo),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      isKm
                                          ? 'បានចម្លងលេខគណនី'
                                          : 'Account number copied',
                                    ),
                                  ),
                                );
                              },
                              child: Icon(
                                Icons.copy_rounded,
                                size: 14,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          summary.account.balance.formatBanking(locale: locale),
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Divider(
                          height: 1,
                          color: isDark ? Colors.white12 : Colors.black12,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isKm ? 'ការប្រាក់បង្គរ' : 'Accrued Interest',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark ? Colors.white54 : Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '+${summary.accruedInterest.formatBanking(locale: locale)}',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    isKm ? 'ប៉ាន់ស្មាន 30 ថ្ងៃ' : 'Est. 30-Day',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark ? Colors.white54 : Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '+${summary.estimatedMonthlyInterest.formatBanking(locale: locale)}',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? Colors.white : Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Minimum balance warning banner
                  if (summary.isBelowMinBalance) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE11D48).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFE11D48).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: Color(0xFFE11D48),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isKm
                                  ? 'សមតុល្យទាបជាងអប្បបរមា (${summary.product.minBalance.formatBanking(locale: locale)})។ ការប្រាក់ប្រចាំថ្ងៃនឹងត្រូវផ្អាករហូតដល់សមតុល្យគ្រប់អប្បបរមា។'
                                  : 'Balance is below minimum (${summary.product.minBalance.formatBanking(locale: locale)}). Daily interest pauses until minimum balance is met.',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFE11D48),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),

                  // Deposit & Withdraw reusing Module 2 transfer flow
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => context.push(AppRoutes.transfer),
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                isDark ? Colors.white : theme.colorScheme.primary,
                            foregroundColor:
                                isDark ? Colors.black : Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.south_west_rounded, size: 18),
                          label: Text(
                            isKm ? 'ដាក់ប្រាក់' : 'Deposit',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => context.push(AppRoutes.transfer),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.north_east_rounded, size: 18),
                          label: Text(
                            isKm ? 'ដកប្រាក់' : 'Withdraw',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Clearly labeled DEMO-ONLY interest payout test button
                  OutlinedButton.icon(
                    onPressed: _isSimulating || summary.isBelowMinBalance
                        ? null
                        : () => _simulateInterestPayout(summary),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: const StadiumBorder(),
                    ),
                    icon: _isSimulating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_graph_rounded, size: 18),
                    label: Text(
                      isKm
                          ? 'សាកល្បងទូទាត់ការប្រាក់ 30 ថ្ងៃ (Demo)'
                          : 'Simulate 30-Day Interest Payout (Demo)',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),

                  const SizedBox(height: 14),
                  Builder(
                    builder: (context) {
                      final earmarkedMinor =
                          ref.watch(earmarkedByAccountProvider)[summary.account.id] ??
                              BigInt.zero;
                      final unallocatedMinor =
                          summary.account.balance.minorUnits > earmarkedMinor
                              ? summary.account.balance.minorUnits - earmarkedMinor
                              : BigInt.zero;
                      final earmarked = Money.fromMinorUnits(
                        earmarkedMinor,
                        summary.account.currency,
                      );
                      final unallocated = Money.fromMinorUnits(
                        unallocatedMinor,
                        summary.account.currency,
                      );

                      return InkWell(
                        onTap: () => context.push(
                          AppRoutes.savingsGoals,
                          extra: summary.account.id,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        child: GlassContainer(
                          borderRadius: 18,
                          padding: const EdgeInsets.all(14),
                          child: Row(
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
                                  Icons.flag_outlined,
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
                                      isKm
                                          ? 'គោលដៅសន្សំលើគណនីនេះ'
                                          : 'Goals on This Account',
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isKm
                                          ? 'បានបែងចែក៖ ${earmarked.formatBanking(locale: locale)} • ទំនេរ៖ ${unallocated.formatBanking(locale: locale)}'
                                          : 'Earmarked: ${earmarked.formatBanking(locale: locale)} • Unallocated: ${unallocated.formatBanking(locale: locale)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: isDark
                                            ? Colors.white60
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: isDark ? Colors.white54 : Colors.black45,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 22),
                  Text(
                    isKm ? 'ប្រវត្តិការប្រាក់' : 'Interest History',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),

                  historyAsync.when(
                    loading: () => const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    error: (err, _) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        err is SavingsFailure
                            ? err.localizedMessage(isKm: isKm)
                            : (isKm
                                ? 'មិនអាចផ្ទុកប្រវត្តិការប្រាក់បានទេ។'
                                : 'Could not load interest history.'),
                      ),
                    ),
                    data: (entries) {
                      if (entries.isEmpty) {
                        return GlassContainer(
                          borderRadius: 16,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Icon(
                                Icons.percent_rounded,
                                size: 32,
                                color: isDark ? Colors.white38 : Colors.black38,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                isKm
                                    ? 'មិនទាន់មានប្រវត្តិទូទាត់ការប្រាក់នៅឡើយទេ'
                                    : 'No interest payouts yet',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: isDark ? Colors.white60 : Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return GlassContainer(
                        borderRadius: 18,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: [
                            for (var i = 0; i < entries.length; i++) ...[
                              if (i > 0)
                                Divider(
                                  height: 1,
                                  color: isDark ? Colors.white10 : Colors.black12,
                                ),
                              ListTile(
                                leading: CircleAvatar(
                                  radius: 18,
                                  backgroundColor:
                                      const Color(0xFF10B981).withValues(alpha: 0.15),
                                  child: const Icon(
                                    Icons.percent_rounded,
                                    size: 16,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                                title: Text(
                                  isKm ? 'ការប្រាក់សន្សំ' : 'Savings Interest',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                ),
                                subtitle: Text(
                                  '${DateFormat.yMMMd(locale).format(entries[i].createdAt.toLocal())}${entries[i].note != null ? ' • ${entries[i].note}' : ''}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: isDark ? Colors.white54 : Colors.black54,
                                  ),
                                ),
                                trailing: Text(
                                  '+${entries[i].amount.formatBanking(locale: locale)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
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

