import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/banking_suite/domain/mono_red_tokens.dart';
import 'package:demo_bank_app/features/dashboard/domain/monthly_summary.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Card displaying the current month's Income vs Expense KPI metrics
/// alongside an interactive weekly bar chart (fl_chart) for USD and KHR.
class MonthlySummaryCard extends ConsumerStatefulWidget {
  const MonthlySummaryCard({
    super.key,
    required this.localeCode,
    this.selectedWeek,
    this.onWeekTap,
    this.monoRedMode = false,
  });

  final String localeCode;
  final String? selectedWeek;
  final ValueChanged<String>? onWeekTap;
  final bool monoRedMode;

  @override
  ConsumerState<MonthlySummaryCard> createState() => _MonthlySummaryCardState();
}

class _MonthlySummaryCardState extends ConsumerState<MonthlySummaryCard> {
  CurrencyCode _selectedCurrency = CurrencyCode.usd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final summaryAsync = ref.watch(monthlySummaryProvider);

    final now = DateTime.now();
    final monthYearFormatted =
        DateFormat.yMMMM(widget.localeCode).format(now);

    return GlassContainer(
      hasSheen: true,
      padding: const EdgeInsets.all(18),
      borderRadius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Icon + Title + Month + Currency Selector Pills
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFF0F141A).withValues(alpha: 0.06),
                ),
                child: Icon(
                  Icons.bar_chart_rounded,
                  size: 19,
                  color: isDark ? Colors.white : const Color(0xFF0F141A),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.monthlySummaryTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      monthYearFormatted,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              // Currency toggle pill (USD / KHR)
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CurrencyTogglePill(
                      label: 'USD',
                      isSelected: _selectedCurrency == CurrencyCode.usd,
                      onTap: () {
                        setState(() => _selectedCurrency = CurrencyCode.usd);
                      },
                      isDark: isDark,
                    ),
                    _CurrencyTogglePill(
                      label: 'KHR',
                      isSelected: _selectedCurrency == CurrencyCode.khr,
                      onTap: () {
                        setState(() => _selectedCurrency = CurrencyCode.khr);
                      },
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Content body
          summaryAsync.when(
            loading: () => const SizedBox(
              height: 220,
              child: Center(
                child: CircularProgressIndicator.adaptive(),
              ),
            ),
            error: (err, _) => SizedBox(
              height: 140,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.errorStateDefault,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => ref.invalidate(monthlySummaryProvider),
                      child: Text(l10n.retryButton),
                    ),
                  ],
                ),
              ),
            ),
            data: (summary) {
              final isUsd = _selectedCurrency == CurrencyCode.usd;
              final income = isUsd ? summary.incomeUsd : summary.incomeKhr;
              final expense = isUsd ? summary.expenseUsd : summary.expenseKhr;
              final net = isUsd ? summary.getNetUsd() : summary.getNetKhr();
              final weeklyBars =
                  isUsd ? summary.weeklyBarsUsd : summary.weeklyBarsKhr;

              final formattedIncome =
                  '+${income.formatBanking(locale: widget.localeCode)}';
              final formattedExpense =
                  '-${expense.formatBanking(locale: widget.localeCode)}';
              final formattedNet =
                  '${net.isNegative ? '' : '+'}${net.formatBanking(locale: widget.localeCode)}';

    final incomeColor = widget.monoRedMode
        ? MonoRedTokens.incomeBar
        : const Color(0xFF10B981);
    final expenseColor = widget.monoRedMode
        ? MonoRedTokens.expenseBar
        : const Color(0xFFEF4444);
    final netColor = net.isNegative
        ? expenseColor
        : (widget.monoRedMode
            ? MonoRedTokens.textPrimary
            : const Color(0xFF38BDF8));

    return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // KPI cards: Income vs Expense vs Net
                  Row(
                    children: [
                      Expanded(
                        child: _KpiMetricBox(
                          title: l10n.incomeLabel,
                          amount: formattedIncome,
                          color: incomeColor,
                          icon: Icons.arrow_downward_rounded,
                          isDark: isDark,
                          theme: theme,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _KpiMetricBox(
                          title: l10n.expenseLabel,
                          amount: formattedExpense,
                          color: expenseColor,
                          icon: Icons.arrow_upward_rounded,
                          isDark: isDark,
                          theme: theme,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _KpiMetricBox(
                          title: widget.localeCode == 'km'
                              ? 'លំហូរសុទ្ធ'
                              : 'Net Cash Flow',
                          amount: formattedNet,
                          color: netColor,
                          icon: Icons.swap_vert_rounded,
                          isDark: isDark,
                          theme: theme,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Weekly Bar Chart
                  SizedBox(
                    height: 160,
                    child: _WeeklyBarChart(
                      weeklyBars: weeklyBars,
                      currency: _selectedCurrency,
                      localeCode: widget.localeCode,
                      isDark: isDark,
                      incomeColor: incomeColor,
                      expenseColor: expenseColor,
                      selectedWeek: widget.selectedWeek,
                      onWeekTap: widget.onWeekTap,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Chart Legend
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _LegendIndicator(
                        color: incomeColor,
                        label: l10n.incomeLabel,
                        isDark: isDark,
                      ),
                      const SizedBox(width: 20),
                      _LegendIndicator(
                        color: expenseColor,
                        label: l10n.expenseLabel,
                        isDark: isDark,
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CurrencyTogglePill extends StatelessWidget {
  const _CurrencyTogglePill({
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.isDark,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? Colors.white : const Color(0xFF0F141A))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: isSelected
                ? (isDark ? Colors.black : Colors.white)
                : (isDark ? Colors.white70 : const Color(0xFF64748B)),
          ),
        ),
      ),
    );
  }
}

class _KpiMetricBox extends StatelessWidget {
  const _KpiMetricBox({
    required this.title,
    required this.amount,
    required this.color,
    required this.icon,
    required this.isDark,
    required this.theme,
  });

  final String title;
  final String amount;
  final Color color;
  final IconData icon;
  final bool isDark;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amount,
              maxLines: 1,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyBarChart extends StatelessWidget {
  const _WeeklyBarChart({
    required this.weeklyBars,
    required this.currency,
    required this.localeCode,
    required this.isDark,
    required this.incomeColor,
    required this.expenseColor,
    this.selectedWeek,
    this.onWeekTap,
  });

  final List<WeeklyBarData> weeklyBars;
  final CurrencyCode currency;
  final String localeCode;
  final bool isDark;
  final Color incomeColor;
  final Color expenseColor;
  final String? selectedWeek;
  final ValueChanged<String>? onWeekTap;

  @override
  Widget build(BuildContext context) {
    double maxVal = 0;
    for (final bar in weeklyBars) {
      if (bar.incomeMajor > maxVal) maxVal = bar.incomeMajor;
      if (bar.expenseMajor > maxVal) maxVal = bar.expenseMajor;
    }
    if (maxVal == 0) maxVal = 100;

    final barGroups = <BarChartGroupData>[];
    for (int i = 0; i < weeklyBars.length; i++) {
      final week = weeklyBars[i];
      final isDimmed = selectedWeek != null && week.label != selectedWeek;
      final opacity = isDimmed ? 0.35 : 1.0;
      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: week.incomeMajor,
              color: incomeColor.withValues(alpha: opacity),
              width: 10,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            ),
            BarChartRodData(
              toY: week.expenseMajor,
              color: expenseColor.withValues(alpha: opacity),
              width: 10,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            ),
          ],
        ),
      );
    }

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxVal * 1.25,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: (maxVal * 1.25) / 4,
          getDrawingHorizontalLine: (value) => FlLine(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.05),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchCallback: (event, response) {
            if (onWeekTap == null) return;
            if (event is FlTapUpEvent && response?.spot != null) {
              final idx = response!.spot!.touchedBarGroupIndex;
              if (idx >= 0 && idx < weeklyBars.length) {
                onWeekTap!(weeklyBars[idx].label);
              }
            }
          },
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final isIncome = rodIndex == 0;
              final weekNum = group.x.toInt() + 1;
              final amountStr = currency == CurrencyCode.usd
                  ? '\$${rod.toY.toStringAsFixed(2)}'
                  : '៛${rod.toY.toStringAsFixed(0)}';
              final typeStr = isIncome ? 'Income' : 'Expense';
              return BarTooltipItem(
                'W$weekNum $typeStr\n$amountStr',
                TextStyle(
                  color: isIncome ? incomeColor : expenseColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          show: true,
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, meta) {
                final idx = val.toInt();
                if (idx < 0 || idx >= weeklyBars.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    weeklyBars[idx].label,
                    style: TextStyle(
                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: barGroups,
      ),
    );
  }
}

class _LegendIndicator extends StatelessWidget {
  const _LegendIndicator({
    required this.color,
    required this.label,
    required this.isDark,
  });

  final Color color;
  final String label;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? Colors.white70 : const Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

