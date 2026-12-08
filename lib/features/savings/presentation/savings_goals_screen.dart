import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/savings/domain/goal_projection_calculator.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goal.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/widgets/goal_visuals.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

enum _GoalFilter { all, active, completed, paused }

class SavingsGoalsScreen extends ConsumerStatefulWidget {
  const SavingsGoalsScreen({super.key, this.initialAccountId});

  final String? initialAccountId;

  @override
  ConsumerState<SavingsGoalsScreen> createState() => _SavingsGoalsScreenState();
}

class _SavingsGoalsScreenState extends ConsumerState<SavingsGoalsScreen> {
  _GoalFilter _filter = _GoalFilter.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final goalsAsync = ref.watch(savingsGoalsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'គោលដៅសន្សំ' : 'Savings Goals'),
        actions: [
          IconButton(
            tooltip: isKm ? 'បង្កើតគោលដៅថ្មី' : 'Create Goal',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.push(
              AppRoutes.createSavingsGoal,
              extra: widget.initialAccountId,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(savingsGoalsProvider.notifier).refresh(),
          child: goalsAsync.when(
            loading: () => const _GoalsLoadingState(),
            error: (err, _) {
              final isOffline = err is SavingsFailure &&
                  err.code == SavingsFailureCode.network;
              final message = err is SavingsFailure
                  ? err.localizedMessage(isKm: isKm)
                  : (isKm
                      ? 'មិនអាចផ្ទុកគោលដៅសន្សំបានទេ។'
                      : 'Failed to load savings goals.');
              return _GoalsErrorState(
                isOffline: isOffline,
                message: message,
                isKm: isKm,
                onRetry: () => ref
                    .read(savingsGoalsProvider.notifier)
                    .refresh(showLoading: true),
              );
            },
            data: (allGoals) {
              final scoped = widget.initialAccountId != null
                  ? allGoals
                      .where((g) => g.accountId == widget.initialAccountId)
                      .toList()
                  : allGoals;

              final visibleBase =
                  scoped.where((g) => !g.isCancelled).toList();

              if (visibleBase.isEmpty) {
                return _GoalsEmptyState(
                  isKm: isKm,
                  onCreateGoal: () => context.push(
                    AppRoutes.createSavingsGoal,
                    extra: widget.initialAccountId,
                  ),
                );
              }

              final filtered = visibleBase.where((g) {
                return switch (_filter) {
                  _GoalFilter.all => true,
                  _GoalFilter.active => g.status == SavingsGoalStatus.active,
                  _GoalFilter.completed => g.isCompleted,
                  _GoalFilter.paused => g.status == SavingsGoalStatus.paused,
                };
              }).toList();

              BigInt savedUsd = BigInt.zero;
              BigInt savedKhr = BigInt.zero;
              int activeCount = 0;
              int completedCount = 0;
              for (final g in visibleBase) {
                if (g.currency == CurrencyCode.usd) {
                  savedUsd += g.saved.minorUnits;
                } else {
                  savedKhr += g.saved.minorUnits;
                }
                if (g.isCompleted) {
                  completedCount++;
                } else if (g.status == SavingsGoalStatus.active) {
                  activeCount++;
                }
              }

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                children: [
                  // Summary Overview Card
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
                              isKm ? 'ប្រាក់សន្សំតាមគោលដៅសរុប' : 'Total in Goals',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: isDark ? Colors.white70 : Colors.black54,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : Colors.black.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                isKm
                                    ? '$activeCount កំពុងសន្សំ • $completedCount សម្រេច'
                                    : '$activeCount active • $completedCount done',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white70 : Colors.black54,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (savedUsd > BigInt.zero || savedKhr == BigInt.zero)
                          Text(
                            Money.fromMinorUnits(savedUsd, CurrencyCode.usd)
                                .formatBanking(locale: locale),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        if (savedKhr > BigInt.zero) ...[
                          const SizedBox(height: 4),
                          Text(
                            Money.fromMinorUnits(savedKhr, CurrencyCode.khr)
                                .formatBanking(locale: locale),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip(
                          _GoalFilter.all,
                          isKm ? 'ទាំងអស់ (${visibleBase.length})' : 'All (${visibleBase.length})',
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          _GoalFilter.active,
                          isKm ? 'កំពុងសន្សំ' : 'Active',
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          _GoalFilter.completed,
                          isKm ? 'សម្រេច' : 'Completed',
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          _GoalFilter.paused,
                          isKm ? 'ផ្អាក' : 'Paused',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (filtered.isEmpty)
                    GlassContainer(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        isKm
                            ? 'មិនមានគោលដៅក្នុងប្រភេទនេះទេ។'
                            : 'No goals match this filter.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    )
                  else
                    ...filtered.map(
                      (goal) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _SavingsGoalCard(
                          goal: goal,
                          locale: locale,
                          isKm: isKm,
                          onTap: () => context.push(
                            AppRoutes.savingsGoalDetailPath(goal.id),
                          ),
                        ),
                      ),
                    ),

                  const SizedBox(height: 6),
                  FilledButton.icon(
                    onPressed: () => context.push(
                      AppRoutes.createSavingsGoal,
                      extra: widget.initialAccountId,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          isDark ? Colors.white : theme.colorScheme.primary,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.flag_outlined, size: 18),
                    label: Text(
                      isKm ? 'បង្កើតគោលដៅសន្សំថ្មី' : 'Create New Goal',
                      style: const TextStyle(fontWeight: FontWeight.w700),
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

  Widget _buildFilterChip(_GoalFilter value, String label) {
    final selected = _filter == value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filter = value),
      selectedColor: isDark ? Colors.white : Colors.black,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: selected
            ? (isDark ? Colors.black : Colors.white)
            : (isDark ? Colors.white70 : Colors.black87),
      ),
    );
  }
}

class _SavingsGoalCard extends StatelessWidget {
  const _SavingsGoalCard({
    required this.goal,
    required this.locale,
    required this.isKm,
    required this.onTap,
  });

  final SavingsGoal goal;
  final String locale;
  final bool isKm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final projection = GoalProjectionCalculator.compute(goal);
    final accent = GoalVisuals.colorFromHex(goal.colorHex);
    final paceColor = GoalVisuals.paceColor(projection.paceStatus);

    String deadlineCaption;
    if (goal.deadline == null) {
      deadlineCaption = isKm ? 'គ្មានកំណត់ថ្ងៃបញ្ចប់' : 'No deadline';
    } else {
      final dateStr = DateFormat.yMMMd(locale).format(goal.deadline!);
      final days = projection.daysLeft ?? 0;
      if (goal.isCompleted) {
        deadlineCaption = isKm ? 'គោលដៅ៖ $dateStr' : 'Target: $dateStr';
      } else if (days < 0) {
        deadlineCaption = isKm
            ? 'ផុតកំណត់ ${days.abs()} ថ្ងៃ ($dateStr)'
            : '${days.abs()}d overdue ($dateStr)';
      } else if (days == 0) {
        deadlineCaption = isKm ? 'ថ្ងៃចុងក្រោយ ($dateStr)' : 'Due today ($dateStr)';
      } else {
        deadlineCaption = isKm
            ? 'នៅសល់ $days ថ្ងៃ • $dateStr'
            : '$days days left • $dateStr';
      }
    }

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
                GoalProgressRing(
                  progress: projection.progressRatio,
                  color: accent,
                  size: 48,
                  strokeWidth: 4.5,
                  child: Icon(
                    GoalVisuals.iconForKey(goal.icon),
                    size: 20,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              goal.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _PaceBadge(
                            label: goal.status == SavingsGoalStatus.paused
                                ? goal.status.localizedLabel(isKm: isKm)
                                : projection.paceStatus
                                    .localizedLabel(isKm: isKm),
                            color: goal.status == SavingsGoalStatus.paused
                                ? const Color(0xFF94A3B8)
                                : paceColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        deadlineCaption,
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
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: projection.progressRatio,
                minHeight: 7,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    '${goal.saved.formatBanking(locale: locale)} / ${goal.target.formatBanking(locale: locale)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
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
          ],
        ),
      ),
    );
  }
}

class _PaceBadge extends StatelessWidget {
  const _PaceBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _GoalsLoadingState extends StatelessWidget {
  const _GoalsLoadingState();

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

class _GoalsEmptyState extends StatelessWidget {
  const _GoalsEmptyState({required this.isKm, required this.onCreateGoal});

  final bool isKm;
  final VoidCallback onCreateGoal;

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
          Icons.flag_outlined,
          size: 64,
          color: isDark ? Colors.white38 : Colors.black38,
        ),
        const SizedBox(height: 16),
        Text(
          isKm ? 'មិនទាន់មានគោលដៅសន្សំទេ' : 'No Savings Goals Yet',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          isKm
              ? 'បង្កើតគោលដៅសន្សំដូចជា មូលនិធិបន្ទាន់ ដំណើរកម្សាន្ត ឬទិញឧបករណ៍ថ្មី ដើម្បីតាមដានវឌ្ឍនភាពរបស់អ្នក។'
              : 'Create a goal bucket inside your savings account to track progress toward emergencies, travel, or big purchases.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: onCreateGoal,
          style: FilledButton.styleFrom(
            backgroundColor: isDark ? Colors.white : theme.colorScheme.primary,
            foregroundColor: isDark ? Colors.black : Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: const StadiumBorder(),
          ),
          icon: const Icon(Icons.add_rounded),
          label: Text(
            isKm ? 'បង្កើតគោលដៅដំបូង' : 'Create Your First Goal',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _GoalsErrorState extends StatelessWidget {
  const _GoalsErrorState({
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

