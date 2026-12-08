import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/presentation/auto_save_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class AutoSaveHistoryScreen extends ConsumerStatefulWidget {
  const AutoSaveHistoryScreen({super.key, this.ruleId});

  final String? ruleId;

  @override
  ConsumerState<AutoSaveHistoryScreen> createState() =>
      _AutoSaveHistoryScreenState();
}

class _AutoSaveHistoryScreenState extends ConsumerState<AutoSaveHistoryScreen> {
  AutoSaveRunStatus? _statusFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final runsAsync = ref.watch(autoSaveRunsProvider(widget.ruleId));

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'ប្រវត្តិសន្សំស្វ័យប្រវត្តិ' : 'Auto-Save History'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(autoSaveRunsProvider(widget.ruleId));
            await ref.read(autoSaveRunsProvider(widget.ruleId).future);
          },
          child: runsAsync.when(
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
                                ? 'មិនអាចផ្ទុកប្រវត្តិបានទេ។'
                                : 'Failed to load run history.'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: () =>
                            ref.invalidate(autoSaveRunsProvider(widget.ruleId)),
                        child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
                      ),
                    ],
                  ),
                ),
              );
            },
            data: (runs) {
              if (runs.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  children: [
                    const SizedBox(height: 56),
                    Icon(
                      Icons.history_rounded,
                      size: 56,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isKm
                          ? 'មិនទាន់មានប្រវត្តិដំណើរការនៅឡើយទេ'
                          : 'No Auto-Save Runs Yet',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isKm
                          ? 'រាល់ការសន្សំជោគជ័យ ការរំលង (Skip) ឬកំហុស នឹងបង្ហាញនៅទីនេះជាមួយមូលហេតុច្បាស់លាស់។'
                          : 'Every scheduled or round-up execution — including skips and reasons — will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                );
              }

              final filtered = _statusFilter == null
                  ? runs
                  : runs.where((r) => r.status == _statusFilter).toList();

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: Text(
                            isKm
                                ? 'ទាំងអស់ (${runs.length})'
                                : 'All (${runs.length})',
                          ),
                          selected: _statusFilter == null,
                          onSelected: (_) =>
                              setState(() => _statusFilter = null),
                        ),
                        const SizedBox(width: 8),
                        ...AutoSaveRunStatus.values.map(
                          (st) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(st.localizedLabel(isKm: isKm)),
                              selected: _statusFilter == st,
                              onSelected: (_) =>
                                  setState(() => _statusFilter = st),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (filtered.isEmpty)
                    GlassContainer(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        isKm ? 'មិនមានទិន្នន័យក្នុងប្រភេទនេះទេ។' : 'No runs in this status.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    )
                  else
                    GlassContainer(
                      borderRadius: 18,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          for (var i = 0; i < filtered.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                            _RunTile(
                              run: filtered[i],
                              locale: locale,
                              isKm: isKm,
                            ),
                          ],
                        ],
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

class _RunTile extends StatelessWidget {
  const _RunTile({
    required this.run,
    required this.locale,
    required this.isKm,
  });

  final AutoSaveRun run;
  final String locale;
  final bool isKm;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = switch (run.status) {
      AutoSaveRunStatus.success => const Color(0xFF10B981),
      AutoSaveRunStatus.skipped => const Color(0xFF64748B),
      AutoSaveRunStatus.failed => const Color(0xFFEF4444),
    };
    final icon = switch (run.status) {
      AutoSaveRunStatus.success => Icons.check_circle_outline_rounded,
      AutoSaveRunStatus.skipped => Icons.skip_next_rounded,
      AutoSaveRunStatus.failed => Icons.error_outline_rounded,
    };

    final reasonText = AutoSaveRun.localizedReason(run.reason, isKm: isKm);

    return ListTile(
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: 0.14),
        child: Icon(icon, size: 18, color: color),
      ),
      title: Text(
        '${run.goalName ?? (isKm ? 'គោលដៅសន្សំ' : 'Goal')}${run.ruleType != null ? ' • ${run.ruleType!.localizedLabel(isKm: isKm)}' : ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
      subtitle: Text(
        '${DateFormat.yMMMd(locale).add_jm().format(run.createdAt.toLocal())}${reasonText.isNotEmpty ? '\n$reasonText' : ''}',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          color: isDark ? Colors.white60 : Colors.black54,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            run.status == AutoSaveRunStatus.success
                ? '+${run.amount.formatBanking(locale: locale)}'
                : run.status.localizedLabel(isKm: isKm),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

