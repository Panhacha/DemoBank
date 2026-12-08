import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/presentation/auto_save_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

class AutoSaveRulesScreen extends ConsumerStatefulWidget {
  const AutoSaveRulesScreen({super.key});

  @override
  ConsumerState<AutoSaveRulesScreen> createState() =>
      _AutoSaveRulesScreenState();
}

class _AutoSaveRulesScreenState extends ConsumerState<AutoSaveRulesScreen> {
  static const _uuid = Uuid();
  String? _busyRuleId;

  Future<void> _refreshAll() async {
    ref.invalidate(autoSaveRunsProvider(null));
    await Future.wait([
      ref.read(autoSaveRulesProvider.notifier).refresh(),
      ref.read(savingsGoalsProvider.notifier).refresh(),
      ref.read(savingsAccountsProvider.notifier).refresh(),
      ref.read(accountsProvider.notifier).refresh(),
    ]);
  }

  Future<void> _toggleStatus(AutoSaveRule rule) async {
    if (_busyRuleId != null) return;
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final nextStatus = rule.status == AutoSaveStatus.active
        ? AutoSaveStatus.paused
        : AutoSaveStatus.active;

    setState(() => _busyRuleId = rule.id);
    try {
      await ref
          .read(autoSaveRepositoryProvider)
          .setRuleStatus(ruleId: rule.id, status: nextStatus);
      await ref.read(autoSaveRulesProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              nextStatus == AutoSaveStatus.active
                  ? (isKm ? 'បានបន្តក្បួនសន្សំស្វ័យប្រវត្តិ។' : 'Auto-save rule resumed.')
                  : (isKm ? 'បានផ្អាកក្បួនសន្សំស្វ័យប្រវត្តិ។' : 'Auto-save rule paused.'),
            ),
          ),
        );
    } on SavingsFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.localizedMessage(isKm: isKm))),
      );
    } finally {
      if (mounted) setState(() => _busyRuleId = null);
    }
  }

  Future<void> _deleteRule(AutoSaveRule rule) async {
    if (_busyRuleId != null) return;
    final isKm = Localizations.localeOf(context).languageCode == 'km';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isKm ? 'លុបក្បួនសន្សំស្វ័យប្រវត្តិ?' : 'Delete Auto-Save Rule?'),
        content: Text(
          isKm
              ? 'ក្បួនសន្សំសម្រាប់ "${rule.goalName ?? ''}" នឹងឈប់ដំណើរការ។ ប្រាក់ដែលបានសន្សំរួចនៅតែរក្សាទុកដដែល។'
              : 'This rule for "${rule.goalName ?? ''}" will stop running. Existing saved funds are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isKm ? 'បោះបង់' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Colors.white,
            ),
            child: Text(isKm ? 'លុបចោល' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busyRuleId = rule.id);
    try {
      await ref
          .read(autoSaveRepositoryProvider)
          .setRuleStatus(ruleId: rule.id, status: AutoSaveStatus.cancelled);
      await ref.read(autoSaveRulesProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isKm ? 'បានលុបក្បួនសន្សំស្វ័យប្រវត្តិ។' : 'Auto-save rule deleted.',
          ),
        ),
      );
    } on SavingsFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.localizedMessage(isKm: isKm))),
      );
    } finally {
      if (mounted) setState(() => _busyRuleId = null);
    }
  }

  Future<void> _runNow(AutoSaveRule rule) async {
    if (_busyRuleId != null) return;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    setState(() => _busyRuleId = rule.id);
    try {
      final result = await ref.read(autoSaveRepositoryProvider).runRuleNow(
            ruleId: rule.id,
            currency: rule.currency,
            idempotencyKey: _uuid.v4(),
          );
      await _refreshAll();
      if (!mounted) return;

      final isSuccess = result.status == AutoSaveRunStatus.success;
      final reasonText = AutoSaveRun.localizedReason(result.reason, isKm: isKm);

      ref.read(notificationsProvider.notifier).addNotification(
            NotificationItem(
              id: 'notif-asv-${DateTime.now().millisecondsSinceEpoch}',
              title: isSuccess
                  ? (isKm ? 'សន្សំស្វ័យប្រវត្តិជោគជ័យ' : 'Auto-Save Completed')
                  : (isKm ? 'រំលងការសន្សំស្វ័យប្រវត្តិ' : 'Auto-Save Skipped'),
              body: isSuccess
                  ? '${rule.goalName ?? ''}: +${result.amount.formatBanking(locale: locale)}'
                  : '${rule.goalName ?? ''} • $reasonText',
              timestamp: DateTime.now(),
              isRead: false,
            ),
          );

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor:
                isSuccess ? const Color(0xFF10B981) : const Color(0xFF64748B),
            content: Text(
              isSuccess
                  ? (isKm
                      ? 'បានសន្សំ +${result.amount.formatBanking(locale: locale)} ចូល "${rule.goalName ?? ''}"!'
                      : 'Saved +${result.amount.formatBanking(locale: locale)} to "${rule.goalName ?? ''}"!')
                  : (isKm ? 'បានរំលង៖ $reasonText' : 'Skipped: $reasonText'),
            ),
          ),
        );
    } on SavingsFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.localizedMessage(isKm: isKm))),
      );
    } finally {
      if (mounted) setState(() => _busyRuleId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final rulesAsync = ref.watch(autoSaveRulesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'សន្សំស្វ័យប្រវត្តិ' : 'Auto Save'),
        actions: [
          IconButton(
            tooltip: isKm ? 'ប្រវត្តិដំណើរការ' : 'Run History',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.push(AppRoutes.autoSaveHistory),
          ),
          IconButton(
            tooltip: isKm ? 'បង្កើតក្បួនថ្មី' : 'Create Rule',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.push(AppRoutes.upsertAutoSaveRule),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refreshAll,
          child: rulesAsync.when(
            loading: () => ListView(
              padding: const EdgeInsets.all(18),
              children: List.generate(
                3,
                (_) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: GlassContainer(
                    borderRadius: 20,
                    height: 120,
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              ),
            ),
            error: (err, _) {
              final isOffline = err is SavingsFailure &&
                  err.code == SavingsFailureCode.network;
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
                      Text(
                        err is SavingsFailure
                            ? err.localizedMessage(isKm: isKm)
                            : (isKm
                                ? 'មិនអាចផ្ទុកក្បួនសន្សំស្វ័យប្រវត្តិបានទេ។'
                                : 'Failed to load auto-save rules.'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: () => ref
                            .read(autoSaveRulesProvider.notifier)
                            .refresh(showLoading: true),
                        child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
                      ),
                    ],
                  ),
                ),
              );
            },
            data: (rules) {
              if (rules.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  children: [
                    const SizedBox(height: 44),
                    Icon(
                      Icons.autorenew_rounded,
                      size: 64,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isKm
                          ? 'មិនទាន់មានក្បួនសន្សំស្វ័យប្រវត្តិទេ'
                          : 'No Auto-Save Rules Yet',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isKm
                          ? 'កំណត់ការសន្សំទឹកប្រាក់ថេរ ភាគរយនៃចំណូល ឬ Round-Up រាល់ពេលចំណាយ ដោយមានការការពារសមតុល្យមិនឲ្យលើសកម្រិត។'
                          : 'Automate your goals with fixed schedules, % of income, or spending round-ups — protected by minimum-balance safety guards.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: () =>
                          context.push(AppRoutes.upsertAutoSaveRule),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(
                        isKm ? 'បង្កើតក្បួនដំបូង' : 'Create First Rule',
                      ),
                    ),
                  ],
                );
              }

              final activeCount =
                  rules.where((r) => r.status == AutoSaveStatus.active).length;
              final roundUpCount = rules
                  .where(
                    (r) =>
                        r.status == AutoSaveStatus.active &&
                        r.type == AutoSaveType.roundUp,
                  )
                  .length;

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                children: [
                  // Summary + Safety Banner
                  GlassContainer(
                    borderRadius: 20,
                    hasSheen: true,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isKm
                                        ? 'ក្បួនកំពុងដំណើរការ'
                                        : 'Active Automations',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    isKm
                                        ? '$activeCount សកម្ម • $roundUpCount Round-Up'
                                        : '$activeCount active • $roundUpCount Round-Up',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  context.push(AppRoutes.autoSaveHistory),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                              ),
                              icon: const Icon(Icons.history_rounded, size: 16),
                              label: Text(
                                isKm ? 'ប្រវត្តិ' : 'History',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.verified_user_outlined,
                                size: 16,
                                color: Color(0xFF10B981),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isKm
                                      ? 'សុវត្ថិភាព៖ មិនកាត់លើសសមតុល្យ មិនប៉ះពាល់សមតុល្យអប្បបរមា និងរំលង+ជូនដំណឹងពេលប្រាក់មិនគ្រប់។'
                                      : 'Safety on: never overdraws, protects minimum balance, skips & notifies if funds are low.',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  ...rules.map(
                    (rule) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _AutoSaveRuleCard(
                        rule: rule,
                        locale: locale,
                        isKm: isKm,
                        isBusy: _busyRuleId == rule.id,
                        onToggleStatus: () => _toggleStatus(rule),
                        onEdit: () => context.push(
                          AppRoutes.upsertAutoSaveRule,
                          extra: rule,
                        ),
                        onRunNow: rule.type == AutoSaveType.roundUp ||
                                rule.status != AutoSaveStatus.active
                            ? null
                            : () => _runNow(rule),
                        onDelete: () => _deleteRule(rule),
                      ),
                    ),
                  ),

                  const SizedBox(height: 4),
                  FilledButton.icon(
                    onPressed: () =>
                        context.push(AppRoutes.upsertAutoSaveRule),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      isKm ? 'បន្ថែមក្បួនសន្សំស្វ័យប្រវត្តិ' : 'Add Auto-Save Rule',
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

class _AutoSaveRuleCard extends StatelessWidget {
  const _AutoSaveRuleCard({
    required this.rule,
    required this.locale,
    required this.isKm,
    required this.isBusy,
    required this.onToggleStatus,
    required this.onEdit,
    required this.onDelete,
    this.onRunNow,
  });

  final AutoSaveRule rule;
  final String locale;
  final bool isKm;
  final bool isBusy;
  final VoidCallback onToggleStatus;
  final VoidCallback onEdit;
  final VoidCallback? onRunNow;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = rule.status == AutoSaveStatus.active;
    final statusColor =
        isActive ? const Color(0xFF10B981) : const Color(0xFF94A3B8);

    final ruleSummary = switch (rule.type) {
      AutoSaveType.fixed =>
        '${rule.amount.formatBanking(locale: locale)} • ${rule.frequency.localizedLabel(isKm: isKm)}',
      AutoSaveType.percentOfIncome =>
        '${rule.percentDisplay} ${isKm ? 'នៃចំណូល' : 'of income'} • ${rule.frequency.localizedLabel(isKm: isKm)}',
      AutoSaveType.roundUp => isKm
          ? 'បង្គត់ដល់ ${rule.amount.formatBanking(locale: locale)}${rule.maxPerRun != null ? ' • កម្រិតថ្ងៃ ${rule.maxPerRun!.formatBanking(locale: locale)}' : ''}'
          : 'Round up to ${rule.amount.formatBanking(locale: locale)}${rule.maxPerRun != null ? ' • Daily cap ${rule.maxPerRun!.formatBanking(locale: locale)}' : ''}',
    };

    final iconData = switch (rule.type) {
      AutoSaveType.fixed => Icons.schedule_rounded,
      AutoSaveType.percentOfIncome => Icons.percent_rounded,
      AutoSaveType.roundUp => Icons.change_circle_outlined,
    };

    return GlassContainer(
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.05),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  iconData,
                  size: 20,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rule.goalName ?? (isKm ? 'គោលដៅសន្សំ' : 'Savings Goal'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${rule.type.localizedLabel(isKm: isKm)} • ${rule.fromAccountLabel ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  rule.status.localizedLabel(isKm: isKm),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            ruleSummary,
            style: theme.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          if (rule.nextRunAt != null && rule.type != AutoSaveType.roundUp)
            Text(
              isKm
                  ? 'ដំណើរការបន្ទាប់៖ ${DateFormat.yMMMd(locale).add_jm().format(rule.nextRunAt!.toLocal())}'
                  : 'Next run: ${DateFormat.yMMMd(locale).add_jm().format(rule.nextRunAt!.toLocal())}',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            )
          else if (rule.type == AutoSaveType.roundUp)
            Text(
              isKm
                  ? 'ដំណើរការស្វ័យប្រវត្តិរាល់ពេលចំណាយពីគណនីប្រភព'
                  : 'Triggers automatically on spending from source account',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          if (rule.minSourceBalance.minorUnits > BigInt.zero) ...[
            const SizedBox(height: 3),
            Text(
              isKm
                  ? 'មិនដំណើរការបើសមតុល្យក្រោម ${rule.minSourceBalance.formatBanking(locale: locale)}'
                  : 'Safety floor: skip if balance < ${rule.minSourceBalance.formatBanking(locale: locale)}',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ],
          if (rule.lastStatus != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: (rule.lastStatus == AutoSaveRunStatus.success
                        ? const Color(0xFF10B981)
                        : const Color(0xFF64748B))
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${isKm ? 'លទ្ធផលចុងក្រោយ៖' : 'Last run:'} ${rule.lastStatus!.localizedLabel(isKm: isKm)}'
                '${rule.lastReason != null && rule.lastReason!.isNotEmpty ? ' • ${AutoSaveRun.localizedReason(rule.lastReason, isKm: isKm)}' : ''}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: rule.lastStatus == AutoSaveRunStatus.success
                      ? const Color(0xFF10B981)
                      : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Divider(height: 1, color: isDark ? Colors.white10 : Colors.black12),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              TextButton.icon(
                onPressed: isBusy ? null : onToggleStatus,
                icon: Icon(
                  isActive ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 16,
                ),
                label: Text(
                  isActive
                      ? (isKm ? 'ផ្អាក' : 'Pause')
                      : (isKm ? 'បន្ត' : 'Resume'),
                ),
              ),
              TextButton.icon(
                onPressed: isBusy ? null : onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(isKm ? 'កែប្រែ' : 'Edit'),
              ),
              if (onRunNow != null)
                TextButton.icon(
                  onPressed: isBusy ? null : onRunNow,
                  icon: isBusy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bolt_rounded, size: 16),
                  label: Text(isKm ? 'សាកដំណើរការឥឡូវ' : 'Run Now'),
                ),
              TextButton.icon(
                onPressed: isBusy ? null : onDelete,
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(isKm ? 'លុប' : 'Delete'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

