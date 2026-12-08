import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/spending/domain/budget_calculator.dart';
import 'package:demo_bank_app/features/spending/domain/spending_failure.dart';
import 'package:demo_bank_app/features/spending/presentation/budget_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class BudgetHistoryScreen extends ConsumerStatefulWidget {
  const BudgetHistoryScreen({super.key, this.initialCurrency = CurrencyCode.usd});

  final CurrencyCode initialCurrency;

  @override
  ConsumerState<BudgetHistoryScreen> createState() =>
      _BudgetHistoryScreenState();
}

class _BudgetHistoryScreenState extends ConsumerState<BudgetHistoryScreen> {
  late CurrencyCode _currency;

  @override
  void initState() {
    super.initState();
    _currency = widget.initialCurrency;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final historyAsync = ref.watch(budgetHistoryProvider(_currency));

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'ប្រវត្តិថវិកាប្រចាំខែ' : 'Budget History'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ChoiceChip(
              label: Text(
                _currency.code,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              selected: true,
              onSelected: (_) => setState(() {
                _currency = _currency == CurrencyCode.usd
                    ? CurrencyCode.khr
                    : CurrencyCode.usd;
              }),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(budgetHistoryProvider(_currency));
            await ref.read(budgetHistoryProvider(_currency).future);
          },
          child: historyAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) {
              final isOffline = err is SpendingFailure &&
                  err.code == SpendingFailureCode.network;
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
                        err is SpendingFailure
                            ? err.localizedMessage(isKm: isKm)
                            : (isKm
                                ? 'មិនអាចផ្ទុកប្រវត្តិថវិកាបានទេ។'
                                : 'Failed to load budget history.'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: () =>
                            ref.invalidate(budgetHistoryProvider(_currency)),
                        child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
                      ),
                    ],
                  ),
                ),
              );
            },
            data: (entries) {
              if (entries.isEmpty) {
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
                          ? 'មិនទាន់មានប្រវត្តិថវិកាពីខែមុនៗទេ'
                          : 'No Previous Budget History Yet',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                );
              }

              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  final pct = BudgetCalculator.usedPercent(
                    spentMinor: entry.totalSpent.minorUnits,
                    effectiveLimitMinor: entry.totalLimit.minorUnits,
                  );
                  final ratio = BudgetCalculator.progressRatio(
                    spentMinor: entry.totalSpent.minorUnits,
                    effectiveLimitMinor: entry.totalLimit.minorUnits,
                  );
                  final color = entry.isExceeded
                      ? const Color(0xFFEF4444)
                      : const Color(0xFF10B981);

                  return GlassContainer(
                    borderRadius: 18,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                DateFormat.yMMMM(locale).format(entry.month),
                                style: theme.textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                entry.isExceeded
                                    ? (isKm
                                        ? 'លើស (${entry.exceededCount})'
                                        : 'Exceeded (${entry.exceededCount})')
                                    : (isKm ? 'តាមផែនការ' : 'On Budget'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 7,
                            backgroundColor: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.06),
                            valueColor: AlwaysStoppedAnimation<Color>(color),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${entry.totalSpent.formatBanking(locale: locale)} / ${entry.totalLimit.formatBanking(locale: locale)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$pct%',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

