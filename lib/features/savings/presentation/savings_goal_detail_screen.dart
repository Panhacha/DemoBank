import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/savings/domain/goal_projection_calculator.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goal.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/widgets/goal_visuals.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/presentation/widgets/pin_confirm_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

class SavingsGoalDetailScreen extends ConsumerStatefulWidget {
  const SavingsGoalDetailScreen({super.key, required this.goalId});

  final String goalId;

  @override
  ConsumerState<SavingsGoalDetailScreen> createState() =>
      _SavingsGoalDetailScreenState();
}

class _SavingsGoalDetailScreenState
    extends ConsumerState<SavingsGoalDetailScreen> {
  static const _uuid = Uuid();
  bool _showConfetti = false;
  bool _actionBusy = false;

  Future<void> _refreshAll(CurrencyCode? currency) async {
    ref.invalidate(savingsGoalDetailProvider(widget.goalId));
    if (currency != null) {
      ref.invalidate(
        goalEntriesProvider((goalId: widget.goalId, currency: currency)),
      );
    }
    await Future.wait([
      ref.read(savingsGoalsProvider.notifier).refresh(),
      ref.read(savingsAccountsProvider.notifier).refresh(),
      ref.read(accountsProvider.notifier).refresh(),
    ]);
  }

  Never _rethrowAsTransferPinFailure(SavingsFailure error) {
    final mapped = switch (error.code) {
      SavingsFailureCode.invalidPin => TransferFailureCode.invalidPin,
      SavingsFailureCode.pinLocked => TransferFailureCode.pinLocked,
      SavingsFailureCode.pinNotSet => TransferFailureCode.pinNotSet,
      SavingsFailureCode.belowMinBalance =>
        TransferFailureCode.insufficientFunds,
      SavingsFailureCode.insufficientFunds =>
        TransferFailureCode.insufficientFunds,
      SavingsFailureCode.network => TransferFailureCode.network,
      _ => TransferFailureCode.unknown,
    };
    throw TransferFailure(
      mapped,
      details: error.localizedMessage(
        isKm: Localizations.localeOf(context).languageCode == 'km',
      ),
    );
  }

  void _triggerCompletionCelebration(SavingsGoal goal, bool isKm) {
    setState(() => _showConfetti = true);
    ref.read(notificationsProvider.notifier).addNotification(
          NotificationItem(
            id: 'notif-goal-done-${goal.id}-${DateTime.now().millisecondsSinceEpoch}',
            title: isKm
                ? 'អបអរសាទរ! សម្រេចគោលដៅសន្សំ 100%'
                : 'Congratulations! Goal Completed!',
            body: isKm
                ? 'គោលដៅ "${goal.name}" បានឈានដល់ទឹកប្រាក់គោលដៅហើយ!'
                : 'Your goal "${goal.name}" has reached 100%!',
            timestamp: DateTime.now(),
            isRead: false,
          ),
        );
  }

  Future<void> _openDepositSheet(
    SavingsGoal goal,
    List<BankAccount> allAccounts,
    BigInt totalEarmarkedOnAccount,
  ) async {
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';
    final sameCurrencyAccounts = allAccounts
        .where((a) =>
            a.status == AccountStatus.active && a.currency == goal.currency)
        .toList();

    final linkedSavings = sameCurrencyAccounts
        .where((a) => a.id == goal.accountId)
        .firstOrNull;

    final unallocatedMinor = linkedSavings != null &&
            linkedSavings.balance.minorUnits > totalEarmarkedOnAccount
        ? linkedSavings.balance.minorUnits - totalEarmarkedOnAccount
        : BigInt.zero;

    final idempotencyKey = _uuid.v4();

    final result = await showModalBottomSheet<GoalOperationResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GoalDepositSheet(
        goal: goal,
        sameCurrencyAccounts: sameCurrencyAccounts,
        unallocatedMinor: unallocatedMinor,
        onSubmit: ({
          required String fromAccountId,
          required Money amount,
          String? note,
        }) {
          return ref.read(savingsGoalsRepositoryProvider).depositToGoal(
                goalId: goal.id,
                fromAccountId: fromAccountId,
                amount: amount,
                idempotencyKey: idempotencyKey,
                note: note,
              );
        },
      ),
    );

    if (result == null || !mounted) return;
    await _refreshAll(goal.currency);
    if (!mounted) return;
    if (result.completedNow) {
      _triggerCompletionCelebration(result.goal, isKm);
    } else {
      final deposited = result.entry?.amount;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text(
              isKm
                  ? 'ដាក់ប្រាក់${deposited != null ? ' +${deposited.formatBanking(locale: locale)}' : ''} ចូលគោលដៅជោគជ័យ!'
                  : 'Deposited${deposited != null ? ' +${deposited.formatBanking(locale: locale)}' : ''} to goal!',
            ),
          ),
        );
    }
  }

  Future<void> _openWithdrawSheet(
    SavingsGoal goal,
    List<BankAccount> allAccounts,
  ) async {
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';
    final sameCurrencyAccounts = allAccounts
        .where((a) =>
            a.status == AccountStatus.active && a.currency == goal.currency)
        .toList();

    final idempotencyKey = _uuid.v4();

    final outcome = await showModalBottomSheet<_WithdrawSheetOutcome>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GoalWithdrawSheet(
        goal: goal,
        sameCurrencyAccounts: sameCurrencyAccounts,
        onReleaseToSavings: ({required Money amount, String? note}) {
          return ref.read(savingsGoalsRepositoryProvider).withdrawFromGoal(
                goalId: goal.id,
                toAccountId: goal.accountId,
                amount: amount,
                idempotencyKey: idempotencyKey,
                note: note,
              );
        },
      ),
    );

    if (outcome == null || !mounted) return;

    if (outcome.releasedAmount != null) {
      await _refreshAll(goal.currency);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isKm
                  ? 'បានដោះលែង ${outcome.releasedAmount!.formatBanking(locale: locale)} ត្រឡប់ទៅគណនីសន្សំ។'
                  : 'Released ${outcome.releasedAmount!.formatBanking(locale: locale)} back to savings account.',
            ),
          ),
        );
      return;
    }

    // External withdrawal to another account -> requires PIN confirmation
    final amount = outcome.externalAmount;
    final destId = outcome.externalDestId;
    if (amount == null || destId == null) return;

    final result = await PinConfirmSheet.show(
      context,
      formattedAmount: amount.formatBanking(locale: locale),
      onAuthorizePin: (pin) async {
        try {
          await ref.read(savingsGoalsRepositoryProvider).withdrawFromGoal(
                goalId: goal.id,
                toAccountId: destId,
                amount: amount,
                idempotencyKey: idempotencyKey,
                pin: pin,
                note: outcome.externalNote,
              );
          return idempotencyKey;
        } on SavingsFailure catch (e) {
          _rethrowAsTransferPinFailure(e);
        }
      },
    );

    if (!mounted) return;
    if (result is PinConfirmAuthorized) {
      await _refreshAll(goal.currency);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text(
              isKm
                  ? 'ដកប្រាក់ ${amount.formatBanking(locale: locale)} ពីគោលដៅជោគជ័យ!'
                  : 'Withdrew ${amount.formatBanking(locale: locale)} from goal!',
            ),
          ),
        );
    } else if (result is PinConfirmFailed) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              result.failure.details ??
                  (isKm ? 'ការដកប្រាក់បរាជ័យ។' : 'Withdrawal failed.'),
            ),
          ),
        );
    }
  }

  Future<void> _handleLifecycleAction(SavingsGoal goal, String action) async {
    if (_actionBusy) return;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    if (action == 'cancel') {
      final hasBalance = goal.saved.minorUnits > BigInt.zero;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isKm ? 'លុបចោលគោលដៅសន្សំ?' : 'Cancel Savings Goal?'),
          content: Text(
            hasBalance
                ? (isKm
                    ? 'ទឹកប្រាក់ ${goal.saved.formatBanking(locale: locale)} នឹងត្រូវបានដោះលែងត្រឡប់ទៅសមតុល្យគណនីសន្សំរបស់អ្នកវិញ (មិនបាត់បង់ប្រាក់ទេ)។ សកម្មភាពនេះត្រូវការបញ្ជាក់ PIN។'
                    : '${goal.saved.formatBanking(locale: locale)} will be un-earmarked and released back to your savings account. PIN confirmation is required.')
                : (isKm
                    ? 'តើអ្នកប្រាកដជាចង់លុបចោលគោលដៅ "${goal.name}" មែនទេ?'
                    : 'Are you sure you want to cancel "${goal.name}"?'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(isKm ? 'បោះបង់' : 'Keep Goal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
              ),
              child: Text(isKm ? 'លុបចោលគោលដៅ' : 'Cancel Goal'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      if (hasBalance) {
        final pinResult = await PinConfirmSheet.show(
          context,
          formattedAmount: goal.saved.formatBanking(locale: locale),
          onAuthorizePin: (pin) async {
            try {
              await ref.read(savingsGoalsRepositoryProvider).updateGoalStatus(
                    goalId: goal.id,
                    action: 'cancel',
                    pin: pin,
                  );
              return goal.id;
            } on SavingsFailure catch (e) {
              _rethrowAsTransferPinFailure(e);
            }
          },
        );
        if (!mounted) return;
        if (pinResult is PinConfirmAuthorized) {
          await _refreshAll(goal.currency);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isKm
                    ? 'បានលុបចោលគោលដៅ និងដោះលែងប្រាក់ត្រឡប់ទៅគណនីសន្សំ។'
                    : 'Goal cancelled and funds released back to savings account.',
              ),
            ),
          );
        } else if (pinResult is PinConfirmFailed) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                pinResult.failure.details ??
                    (isKm ? 'ប្រតិបត្តិការបរាជ័យ។' : 'Action failed.'),
              ),
            ),
          );
        }
        return;
      }
    }

    setState(() => _actionBusy = true);
    try {
      final result = await ref
          .read(savingsGoalsRepositoryProvider)
          .updateGoalStatus(goalId: goal.id, action: action);
      await _refreshAll(goal.currency);
      if (!mounted) return;

      if (result.completedNow) {
        _triggerCompletionCelebration(result.goal, isKm);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isKm
                  ? 'បានធ្វើបច្ចុប្បន្នភាពស្ថានភាពគោលដៅជោគជ័យ។'
                  : 'Goal status updated.',
            ),
          ),
        );
      }
    } on SavingsFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.localizedMessage(isKm: isKm))),
      );
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final goalAsync = ref.watch(savingsGoalDetailProvider(widget.goalId));
    final allAccounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final earmarkedMap = ref.watch(earmarkedByAccountProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'ព័ត៌មានគោលដៅសន្សំ' : 'Goal Detail'),
        actions: [
          if (goalAsync.asData?.value != null &&
              !goalAsync.asData!.value!.isCancelled)
            PopupMenuButton<String>(
              onSelected: (action) =>
                  _handleLifecycleAction(goalAsync.asData!.value!, action),
              itemBuilder: (ctx) {
                final g = goalAsync.asData!.value!;
                return [
                  if (g.status == SavingsGoalStatus.active)
                    PopupMenuItem(
                      value: 'pause',
                      child: Text(isKm ? 'ផ្អាកគោលដៅ' : 'Pause Goal'),
                    ),
                  if (g.status == SavingsGoalStatus.paused)
                    PopupMenuItem(
                      value: 'resume',
                      child: Text(isKm ? 'បន្តគោលដៅឡើងវិញ' : 'Resume Goal'),
                    ),
                  if (g.status == SavingsGoalStatus.active ||
                      g.status == SavingsGoalStatus.paused)
                    PopupMenuItem(
                      value: 'complete',
                      child: Text(isKm ? 'សម្គាល់ថាសម្រេច' : 'Mark Completed'),
                    ),
                  PopupMenuItem(
                    value: 'cancel',
                    child: Text(
                      isKm ? 'លុបចោលគោលដៅ' : 'Cancel Goal',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ];
              },
            ),
        ],
      ),
      body: Stack(
        children: [
          SafeArea(
            child: goalAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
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
                                  ? 'មិនអាចផ្ទុកព័ត៌មានគោលដៅបានទេ។'
                                  : 'Failed to load goal detail.'),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonal(
                          onPressed: () => _refreshAll(null),
                          child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              },
              data: (goal) {
                if (goal == null) {
                  return Center(
                    child: Text(
                      isKm ? 'រកមិនឃើញគោលដៅនេះទេ។' : 'Goal not found.',
                    ),
                  );
                }

                final projection = GoalProjectionCalculator.compute(goal);
                final accent = GoalVisuals.colorFromHex(goal.colorHex);
                final paceColor = GoalVisuals.paceColor(projection.paceStatus);
                final totalEarmarked =
                    earmarkedMap[goal.accountId] ?? BigInt.zero;
                final linkedAcc = allAccounts
                    .where((a) => a.id == goal.accountId)
                    .firstOrNull;
                final accountBalance =
                    linkedAcc?.balance ?? goal.accountBalance;
                final entriesAsync = ref.watch(
                  goalEntriesProvider(
                    (goalId: goal.id, currency: goal.currency),
                  ),
                );

                return RefreshIndicator(
                  onRefresh: () => _refreshAll(goal.currency),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                    children: [
                      if (goal.isCompleted) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: const Color(0xFF10B981)
                                  .withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.celebration_rounded,
                                color: Color(0xFF10B981),
                                size: 28,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isKm
                                          ? 'អបអរសាទរ! គោលដៅសម្រេច 100%'
                                          : 'Goal Completed!',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF10B981),
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isKm
                                          ? 'អ្នកអាចរក្សាប្រាក់នេះក្នុងគណនីសន្សំ ឬដកយកទៅប្រើប្រាស់បានគ្រប់ពេល។'
                                          : 'Your funds remain safe in your savings account until you withdraw them.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Hero Progress Ring Card
                      GlassContainer(
                        borderRadius: 22,
                        hasSheen: true,
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                GoalProgressRing(
                                  progress: projection.progressRatio,
                                  color: accent,
                                  size: 74,
                                  strokeWidth: 6,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        GoalVisuals.iconForKey(goal.icon),
                                        size: 20,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                      Text(
                                        '${projection.progressPercent}%',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        goal.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          _PillTag(
                                            label: goal.status
                                                .localizedLabel(isKm: isKm),
                                            color: isDark
                                                ? Colors.white70
                                                : Colors.black87,
                                          ),
                                          _PillTag(
                                            label: projection.paceStatus
                                                .localizedLabel(isKm: isKm),
                                            color: paceColor,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: projection.progressRatio,
                                minHeight: 8,
                                backgroundColor: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : Colors.black.withValues(alpha: 0.06),
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(accent),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isKm ? 'បានសន្សំ' : 'Saved',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark
                                              ? Colors.white54
                                              : Colors.black54,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        goal.saved.formatBanking(locale: locale),
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w800,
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
                                        isKm ? 'គោលដៅសរុប' : 'Target',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark
                                              ? Colors.white54
                                              : Colors.black54,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        goal.target
                                            .formatBanking(locale: locale),
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.black87,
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
                      const SizedBox(height: 14),

                      // Primary Deposit & Withdraw Actions
                      if (!goal.isCancelled)
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed:
                                    goal.status == SavingsGoalStatus.active
                                        ? () => _openDepositSheet(
                                              goal,
                                              allAccounts,
                                              totalEarmarked,
                                            )
                                        : (goal.status ==
                                                SavingsGoalStatus.paused
                                            ? () => _handleLifecycleAction(
                                                  goal,
                                                  'resume',
                                                )
                                            : null),
                                style: FilledButton.styleFrom(
                                  backgroundColor: isDark
                                      ? Colors.white
                                      : theme.colorScheme.primary,
                                  foregroundColor:
                                      isDark ? Colors.black : Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 13),
                                  shape: const StadiumBorder(),
                                ),
                                icon: Icon(
                                  goal.status == SavingsGoalStatus.paused
                                      ? Icons.play_arrow_rounded
                                      : Icons.add_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  goal.status == SavingsGoalStatus.paused
                                      ? (isKm ? 'បន្តគោលដៅ' : 'Resume')
                                      : (isKm ? 'ដាក់ប្រាក់' : 'Deposit'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: goal.saved.minorUnits > BigInt.zero
                                    ? () =>
                                        _openWithdrawSheet(goal, allAccounts)
                                    : null,
                                style: OutlinedButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 13),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(
                                  Icons.north_east_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  isKm ? 'ដកប្រាក់' : 'Withdraw',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 16),

                      // Pace & Projection Card
                      GlassContainer(
                        borderRadius: 18,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isKm
                                  ? 'ការព្យាករណ៍ និងល្បឿនសន្សំ'
                                  : 'Pace & Projections',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _MetricRow(
                              label: isKm ? 'នៅខ្វះទៀត' : 'Remaining to target',
                              value:
                                  goal.remaining.formatBanking(locale: locale),
                            ),
                            const SizedBox(height: 8),
                            _MetricRow(
                              label: isKm ? 'កាលបរិច្ឆេទកំណត់' : 'Deadline',
                              value: goal.deadline == null
                                  ? (isKm ? 'គ្មានកំណត់' : 'Flexible')
                                  : '${DateFormat.yMMMd(locale).format(goal.deadline!)} (${projection.daysLeft! >= 0 ? (isKm ? 'នៅសល់ ${projection.daysLeft} ថ្ងៃ' : '${projection.daysLeft}d left') : (isKm ? 'ផុត ${projection.daysLeft!.abs()} ថ្ងៃ' : '${projection.daysLeft!.abs()}d overdue')})',
                            ),
                            const SizedBox(height: 8),
                            _MetricRow(
                              label: isKm
                                  ? 'ថ្ងៃបញ្ចប់ប៉ាន់ស្មាន (តាមល្បឿនបច្ចុប្បន្ន)'
                                  : 'Projected completion',
                              value: projection.projectedCompletionDate == null
                                  ? (isKm
                                      ? 'ដាក់ប្រាក់ដំបូងដើម្បីគណនា'
                                      : 'Deposit to estimate')
                                  : DateFormat.yMMMd(locale).format(
                                      projection.projectedCompletionDate!,
                                    ),
                            ),
                            if (projection.requiredMonthlySaving != null &&
                                !goal.isCompleted) ...[
                              const SizedBox(height: 8),
                              _MetricRow(
                                label: isKm
                                    ? 'ត្រូវសន្សំប្រចាំខែដើម្បីទាន់ពេល'
                                    : 'Required monthly saving',
                                value:
                                    '${projection.requiredMonthlySaving!.formatBanking(locale: locale)} / ${isKm ? 'ខែ' : 'mo'}',
                                highlight: true,
                              ),
                            ],
                            if (accountBalance != null) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                                child: Divider(height: 1),
                              ),
                              _MetricRow(
                                label: isKm
                                    ? 'គណនីសន្សំភ្ជាប់'
                                    : 'Linked savings account',
                                value:
                                    '${goal.accountNickname ?? goal.accountNo ?? ''} • ${accountBalance.formatBanking(locale: locale)}',
                              ),
                              const SizedBox(height: 6),
                              _MetricRow(
                                label: isKm
                                    ? 'ទឹកប្រាក់បានបែងចែកគ្រប់គោលដៅ'
                                    : 'Total earmarked on account',
                                value: Money.fromMinorUnits(
                                  totalEarmarked,
                                  goal.currency,
                                ).formatBanking(locale: locale),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Immutable Goal Entries History
                      Text(
                        isKm ? 'ប្រវត្តិប្រតិបត្តិការគោលដៅ' : 'Goal History',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      entriesAsync.when(
                        loading: () => const Center(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        error: (err, _) => Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            err is SavingsFailure
                                ? err.localizedMessage(isKm: isKm)
                                : (isKm
                                    ? 'មិនអាចផ្ទុកប្រវត្តិបានទេ។'
                                    : 'Failed to load goal history.'),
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
                                    Icons.receipt_long_outlined,
                                    size: 32,
                                    color: isDark
                                        ? Colors.white38
                                        : Colors.black38,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    isKm
                                        ? 'មិនទាន់មានប្រតិបត្តិការសន្សំនៅឡើយទេ'
                                        : 'No goal transactions yet',
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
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
                                      color: isDark
                                          ? Colors.white10
                                          : Colors.black12,
                                    ),
                                  _GoalEntryTile(
                                    entry: entries[i],
                                    locale: locale,
                                    isKm: isKm,
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (_showConfetti) const Positioned.fill(child: GoalConfettiOverlay()),
        ],
      ),
    );
  }
}

class _GoalDepositSheet extends StatefulWidget {
  const _GoalDepositSheet({
    required this.goal,
    required this.sameCurrencyAccounts,
    required this.unallocatedMinor,
    required this.onSubmit,
  });

  final SavingsGoal goal;
  final List<BankAccount> sameCurrencyAccounts;
  final BigInt unallocatedMinor;
  final Future<GoalOperationResult> Function({
    required String fromAccountId,
    required Money amount,
    String? note,
  }) onSubmit;

  @override
  State<_GoalDepositSheet> createState() => _GoalDepositSheetState();
}

class _GoalDepositSheetState extends State<_GoalDepositSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  late String _selectedSourceId;
  bool _submitting = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    final hasLinked = widget.sameCurrencyAccounts
        .any((a) => a.id == widget.goal.accountId);
    _selectedSourceId = hasLinked && widget.unallocatedMinor > BigInt.zero
        ? widget.goal.accountId
        : (widget.sameCurrencyAccounts.firstOrNull?.id ??
            widget.goal.accountId);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final amount = Money.tryParse(_amountCtrl.text.trim(), widget.goal.currency);
    if (amount == null || amount.minorUnits <= BigInt.zero) {
      setState(() {
        _inlineError = isKm
            ? 'សូមបញ្ចូលចំនួនទឹកប្រាក់ត្រឹមត្រូវ។'
            : 'Please enter a valid amount.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _inlineError = null;
    });

    try {
      final result = await widget.onSubmit(
        fromAccountId: _selectedSourceId,
        amount: amount,
        note: _noteCtrl.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(result);
    } on SavingsFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _inlineError = e.localizedMessage(isKm: isKm);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _inlineError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: GlassContainer(
        borderRadius: 24,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isKm ? 'ដាក់ប្រាក់ចូលគោលដៅ' : 'Deposit to Goal',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              widget.goal.name,
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isKm ? 'ប្រភពទឹកប្រាក់' : 'Source Account',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    ...widget.sameCurrencyAccounts.map((acc) {
                      final isLinked = acc.id == widget.goal.accountId;
                      final isSelected = acc.id == _selectedSourceId;
                      final availMoney = acc.availableBalance ?? acc.balance;
                      final availText = isLinked
                          ? (isKm
                              ? 'សមតុល្យទំនេរក្នុងគណនីសន្សំ៖ ${Money.fromMinorUnits(widget.unallocatedMinor, widget.goal.currency).formatBanking(locale: locale)}'
                              : 'Unallocated in savings: ${Money.fromMinorUnits(widget.unallocatedMinor, widget.goal.currency).formatBanking(locale: locale)}')
                          : (isKm
                              ? 'សមតុល្យអាចប្រើបាន៖ ${availMoney.formatBanking(locale: locale)}'
                              : 'Available: ${availMoney.formatBanking(locale: locale)}');

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: () =>
                              setState(() => _selectedSourceId = acc.id),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? (isDark ? Colors.white : Colors.black)
                                    : (isDark
                                        ? Colors.white12
                                        : Colors.black12),
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${acc.nickname?.isNotEmpty == true ? acc.nickname! : acc.formattedAccountNo}${isLinked ? (isKm ? ' (គណនីសន្សំភ្ជាប់)' : ' (Linked Savings)') : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        availText,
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
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: InputDecoration(
                        labelText: isKm
                            ? 'ចំនួនទឹកប្រាក់ (${widget.goal.currency.code})'
                            : 'Amount (${widget.goal.currency.code})',
                        suffixText: widget.goal.currency.code,
                      ),
                    ),
                    if (widget.goal.remaining.minorUnits > BigInt.zero) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ActionChip(
                          label: Text(
                            isKm
                                ? 'បំពេញនៅសល់ (${widget.goal.remaining.formatBanking(locale: locale)})'
                                : 'Fill remaining (${widget.goal.remaining.formatBanking(locale: locale)})',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onPressed: () {
                            _amountCtrl.text =
                                widget.goal.remaining.toDecimalString();
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: _noteCtrl,
                      maxLength: 80,
                      decoration: InputDecoration(
                        labelText: isKm
                            ? 'កំណត់ចំណាំ (ជាជម្រើស)'
                            : 'Note (Optional)',
                        counterText: '',
                      ),
                    ),
                    if (_inlineError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _inlineError!,
                        style: TextStyle(
                          color: theme.colorScheme.error,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor:
                    isDark ? Colors.white : theme.colorScheme.primary,
                foregroundColor: isDark ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      isKm ? 'បញ្ជាក់ការដាក់ប្រាក់' : 'Confirm Deposit',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WithdrawSheetOutcome {
  const _WithdrawSheetOutcome({
    this.releasedAmount,
    this.externalAmount,
    this.externalDestId,
    this.externalNote,
  });

  final Money? releasedAmount;
  final Money? externalAmount;
  final String? externalDestId;
  final String? externalNote;
}

class _GoalWithdrawSheet extends StatefulWidget {
  const _GoalWithdrawSheet({
    required this.goal,
    required this.sameCurrencyAccounts,
    required this.onReleaseToSavings,
  });

  final SavingsGoal goal;
  final List<BankAccount> sameCurrencyAccounts;
  final Future<GoalOperationResult> Function({
    required Money amount,
    String? note,
  }) onReleaseToSavings;

  @override
  State<_GoalWithdrawSheet> createState() => _GoalWithdrawSheetState();
}

class _GoalWithdrawSheetState extends State<_GoalWithdrawSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  late String _selectedDestId;
  bool _submitting = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    final external = widget.sameCurrencyAccounts
        .where((a) => a.id != widget.goal.accountId)
        .toList();
    _selectedDestId =
        external.isNotEmpty ? external.first.id : widget.goal.accountId;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final amount = Money.tryParse(_amountCtrl.text.trim(), widget.goal.currency);
    if (amount == null || amount.minorUnits <= BigInt.zero) {
      setState(() {
        _inlineError = isKm
            ? 'សូមបញ្ចូលចំនួនទឹកប្រាក់ត្រឹមត្រូវ។'
            : 'Please enter a valid amount.';
      });
      return;
    }
    if (amount.minorUnits > widget.goal.saved.minorUnits) {
      setState(() {
        _inlineError = isKm
            ? 'ទឹកប្រាក់ដកលើសពីចំនួនដែលបានសន្សំក្នុងគោលដៅ។'
            : 'Amount exceeds goal balance.';
      });
      return;
    }

    final requiresPin = _selectedDestId != widget.goal.accountId;
    if (requiresPin) {
      Navigator.of(context).pop(
        _WithdrawSheetOutcome(
          externalAmount: amount,
          externalDestId: _selectedDestId,
          externalNote: _noteCtrl.text.trim(),
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    try {
      await widget.onReleaseToSavings(
        amount: amount,
        note: _noteCtrl.text.trim(),
      );
      if (mounted) {
        Navigator.of(context).pop(_WithdrawSheetOutcome(releasedAmount: amount));
      }
    } on SavingsFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _inlineError = e.localizedMessage(isKm: isKm);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final requiresPin = _selectedDestId != widget.goal.accountId;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: GlassContainer(
        borderRadius: 24,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isKm ? 'ដកប្រាក់ពីគោលដៅ' : 'Withdraw from Goal',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              isKm
                  ? 'អាចដកបាន៖ ${widget.goal.saved.formatBanking(locale: locale)}'
                  : 'Available in goal: ${widget.goal.saved.formatBanking(locale: locale)}',
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isKm ? 'ដកទៅកាន់គណនី' : 'Destination Account',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    ...widget.sameCurrencyAccounts.map((acc) {
                      final isLinked = acc.id == widget.goal.accountId;
                      final isSelected = acc.id == _selectedDestId;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: () =>
                              setState(() => _selectedDestId = acc.id),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? (isDark ? Colors.white : Colors.black)
                                    : (isDark
                                        ? Colors.white12
                                        : Colors.black12),
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${acc.nickname?.isNotEmpty == true ? acc.nickname! : acc.formattedAccountNo}${isLinked ? (isKm ? ' (ទុកក្នុងគណនីសន្សំ)' : ' (Keep in Savings)') : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        isLinked
                                            ? (isKm
                                                ? 'ដោះលែងត្រឡប់ទៅសមតុល្យទំនេរក្នុងគណនីសន្សំ'
                                                : 'Un-earmark back to savings account balance')
                                            : (isKm
                                                ? 'ផ្ទេរទៅគណនីចរន្ត (ត្រូវការបញ្ជាក់ PIN)'
                                                : 'Move to current account (PIN required)'),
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
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: InputDecoration(
                        labelText: isKm
                            ? 'ចំនួនទឹកប្រាក់ដក (${widget.goal.currency.code})'
                            : 'Withdraw Amount (${widget.goal.currency.code})',
                        suffixText: widget.goal.currency.code,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        label: Text(
                          isKm
                              ? 'ដកទាំងអស់ (${widget.goal.saved.formatBanking(locale: locale)})'
                              : 'Withdraw all (${widget.goal.saved.formatBanking(locale: locale)})',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        onPressed: () {
                          _amountCtrl.text = widget.goal.saved.toDecimalString();
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _noteCtrl,
                      maxLength: 80,
                      decoration: InputDecoration(
                        labelText: isKm
                            ? 'មូលហេតុ / កំណត់ចំណាំ (ជាជម្រើស)'
                            : 'Note (Optional)',
                        counterText: '',
                      ),
                    ),
                    if (requiresPin) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF3B82F6).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF3B82F6).withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: Color(0xFF3B82F6),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isKm
                                    ? 'ការដកទៅគណនីផ្សេងត្រូវការ PIN ហើយមិនអាចធ្វើឲ្យសមតុល្យគណនីសន្សំទាបជាងអប្បបរមាបានទេ។'
                                    : 'Requires PIN confirmation and cannot drop the savings account below its minimum balance.',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF3B82F6),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_inlineError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _inlineError!,
                        style: TextStyle(
                          color: theme.colorScheme.error,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor:
                    isDark ? Colors.white : theme.colorScheme.primary,
                foregroundColor: isDark ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      requiresPin
                          ? (isKm
                              ? 'បញ្ជាក់ដោយ PIN និងដកប្រាក់'
                              : 'Confirm with PIN & Withdraw')
                          : (isKm
                              ? 'ដោះលែងទៅគណនីសន្សំ'
                              : 'Release to Savings'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillTag extends StatelessWidget {
  const _PillTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: highlight ? const Color(0xFF10B981) : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _GoalEntryTile extends StatelessWidget {
  const _GoalEntryTile({
    required this.entry,
    required this.locale,
    required this.isKm,
  });

  final GoalEntry entry;
  final String locale;
  final bool isKm;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCredit = entry.type.isCredit;
    final color = isCredit ? const Color(0xFF10B981) : const Color(0xFFEF4444);

    return ListTile(
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: 0.14),
        child: Icon(
          isCredit ? Icons.south_west_rounded : Icons.north_east_rounded,
          size: 16,
          color: color,
        ),
      ),
      title: Text(
        entry.type.localizedLabel(isKm: isKm),
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
      subtitle: Text(
        '${DateFormat.yMMMd(locale).format(entry.createdAt.toLocal())}${entry.note != null && entry.note!.isNotEmpty ? ' • ${entry.note}' : ''}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          color: isDark ? Colors.white54 : Colors.black54,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${isCredit ? '+' : '-'}${entry.amount.formatBanking(locale: locale)}',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            entry.balanceAfter.formatBanking(locale: locale),
            style: TextStyle(
              fontSize: 10.5,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}
