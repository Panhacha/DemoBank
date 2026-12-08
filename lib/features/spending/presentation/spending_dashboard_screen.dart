import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/spending/domain/spending_category.dart';
import 'package:demo_bank_app/features/spending/domain/spending_failure.dart';
import 'package:demo_bank_app/features/spending/domain/spending_visuals.dart';
import 'package:demo_bank_app/features/spending/presentation/spending_providers.dart';
import 'package:demo_bank_app/features/spending/presentation/widgets/change_category_sheet.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class SpendingDashboardScreen extends ConsumerStatefulWidget {
  const SpendingDashboardScreen({super.key});

  @override
  ConsumerState<SpendingDashboardScreen> createState() =>
      _SpendingDashboardScreenState();
}

class _SpendingDashboardScreenState
    extends ConsumerState<SpendingDashboardScreen> {
  final _searchCtrl = TextEditingController();

  CurrencyCode _currency = CurrencyCode.usd;
  TrackingPeriod _period = TrackingPeriod.monthly;
  CategoryKind _breakdownKind = CategoryKind.expense;
  DateTime _anchorDate = _normalizeToday();
  String? _selectedCategoryId;
  String _searchQuery = '';

  static DateTime _normalizeToday() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  DateTime _queryAnchor() {
    if (_period == TrackingPeriod.monthly) {
      return DateTime(_anchorDate.year, _anchorDate.month, 1);
    }
    return DateTime(_anchorDate.year, _anchorDate.month, _anchorDate.day);
  }

  void _shiftAnchor(int delta) {
    setState(() {
      if (_period == TrackingPeriod.daily) {
        _anchorDate = _anchorDate.add(Duration(days: delta));
      } else if (_period == TrackingPeriod.weekly) {
        _anchorDate = _anchorDate.add(Duration(days: delta * 7));
      } else {
        _anchorDate = DateTime(_anchorDate.year, _anchorDate.month + delta, 1);
      }
    });
  }

  String _periodTitle(String locale) {
    final anchor = _queryAnchor();
    return switch (_period) {
      TrackingPeriod.daily => DateFormat.yMMMd(locale).format(anchor),
      TrackingPeriod.weekly => () {
          final weekday = anchor.weekday;
          final start = anchor.subtract(Duration(days: weekday - 1));
          final end = start.add(const Duration(days: 6));
          return '${DateFormat.MMMd(locale).format(start)} – ${DateFormat.MMMd(locale).format(end)}';
        }(),
      TrackingPeriod.monthly => DateFormat.yMMMM(locale).format(anchor),
    };
  }

  void _refreshAll() {
    final anchor = _queryAnchor();
    ref.invalidate(
      spendingSummaryProvider(
        (anchorDate: anchor, currency: _currency, period: _period),
      ),
    );
    ref.invalidate(
      categoryBreakdownProvider((
        anchorDate: anchor,
        currency: _currency,
        kind: _breakdownKind,
        period: _period,
      )),
    );
    ref.invalidate(
      categorizedTransactionsProvider((
        anchorDate: anchor,
        period: _period,
        currency: _currency,
        categoryId: _selectedCategoryId,
        search: _searchQuery,
      )),
    );
    ref.invalidate(spendingCategoriesProvider(false));
  }

  Future<void> _openChangeCategory(
    CategorizedTransaction tx,
    List<SpendingCategory> categories,
  ) async {
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final result = await ChangeCategorySheet.show(
      context,
      transaction: tx,
      categories: categories,
      onSave: ({required String categoryId, required bool applyToSimilar}) {
        return ref.read(spendingRepositoryProvider).setTransactionCategory(
              transactionId: tx.id,
              categoryId: categoryId,
              applyToSimilar: applyToSimilar,
            );
      },
    );

    if (result == null || !mounted) return;
    _refreshAll();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text(
            result.ruleCreated
                ? (isKm
                    ? 'បានផ្លាស់ប្តូរប្រភេទ និងអនុវត្តលើប្រតិបត្តិការស្រដៀងគ្នា (${result.similarUpdated})!'
                    : 'Category updated & rule saved (${result.similarUpdated} similar updated)!')
                : (isKm ? 'បានផ្លាស់ប្តូរប្រភេទជោគជ័យ!' : 'Category updated!'),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';
    final anchor = _queryAnchor();

    final categoriesAsync = ref.watch(spendingCategoriesProvider(false));
    final summaryAsync = ref.watch(
      spendingSummaryProvider(
        (anchorDate: anchor, currency: _currency, period: _period),
      ),
    );
    final breakdownAsync = ref.watch(
      categoryBreakdownProvider((
        anchorDate: anchor,
        currency: _currency,
        kind: _breakdownKind,
        period: _period,
      )),
    );
    final txAsync = ref.watch(
      categorizedTransactionsProvider((
        anchorDate: anchor,
        period: _period,
        currency: _currency,
        categoryId: _selectedCategoryId,
        search: _searchQuery,
      )),
    );

    final visibleCategories = categoriesAsync.asData?.value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'ចំណូល & ចំណាយ' : 'Income & Expense'),
        actions: [
          IconButton(
            tooltip: isKm ? 'ថវិកាប្រចាំខែ' : 'Monthly Budgets',
            icon: const Icon(Icons.account_balance_wallet_outlined),
            onPressed: () => context.push(AppRoutes.budgets),
          ),
          IconButton(
            tooltip: isKm ? 'គ្រប់គ្រងប្រភេទ' : 'Manage Categories',
            icon: const Icon(Icons.category_outlined),
            onPressed: () => context.push(AppRoutes.manageCategories),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => _refreshAll(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              // Currency & Period Controls
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: TrackingPeriod.values.map((p) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(
                                p.localizedLabel(isKm: isKm),
                                style: const TextStyle(fontSize: 12),
                              ),
                              selected: _period == p,
                              onSelected: (_) => setState(() => _period = p),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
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
                ],
              ),
              const SizedBox(height: 10),

              // Date Navigator
              GlassContainer(
                borderRadius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => _shiftAnchor(-1),
                    ),
                    Text(
                      _periodTitle(locale),
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => _shiftAnchor(1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Cashflow Summary Card
              summaryAsync.when(
                loading: () => GlassContainer(
                  borderRadius: 20,
                  height: 150,
                  child: const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (err, _) => _InlineErrorCard(
                  error: err,
                  isKm: isKm,
                  onRetry: _refreshAll,
                ),
                data: (summary) {
                  final netPositive = summary.net.minorUnits >= BigInt.zero;
                  final excludedTotal =
                      summary.savingsMoved.minorUnits +
                          summary.internalMoved.minorUnits;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
                                  child: _SummaryStat(
                                    label: isKm ? 'ចំណូលសរុប' : 'Income',
                                    value:
                                        '+${summary.income.formatBanking(locale: locale)}',
                                    color: const Color(0xFF10B981),
                                  ),
                                ),
                                Expanded(
                                  child: _SummaryStat(
                                    label: isKm ? 'ចំណាយសរុប' : 'Expense',
                                    value:
                                        '-${summary.expense.formatBanking(locale: locale)}',
                                    color: const Color(0xFFEF4444),
                                    alignEnd: true,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Divider(
                              height: 1,
                              color: isDark ? Colors.white12 : Colors.black12,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    isKm ? 'សមតុល្យសុទ្ធ (Net)' : 'Net Cashflow',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    '${netPositive ? '+' : ''}${summary.net.formatBanking(locale: locale)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.end,
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: netPositive
                                          ? const Color(0xFF10B981)
                                          : const Color(0xFFEF4444),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (excludedTotal > BigInt.zero) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.06)
                                      : Colors.black.withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  isKm
                                      ? 'ដកចេញពីចំណូល/ចំណាយ៖ សន្សំ ${summary.savingsMoved.formatBanking(locale: locale)} • ផ្ទេរផ្ទៃក្នុង ${summary.internalMoved.formatBanking(locale: locale)}'
                                      : 'Excluded from totals: Savings ${summary.savingsMoved.formatBanking(locale: locale)} • Internal ${summary.internalMoved.formatBanking(locale: locale)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black54,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      if (summary.buckets.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        GlassContainer(
                          borderRadius: 20,
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                          child: SizedBox(
                            height: 150,
                            child: _CashflowBarChart(buckets: summary.buckets),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),

              // Top Categories Header + Expense/Income Toggle
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isKm ? 'ប្រភេទលេចធ្លោ' : 'Top Categories',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  ChoiceChip(
                    label: Text(
                      isKm ? 'ចំណាយ' : 'Expense',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: _breakdownKind == CategoryKind.expense,
                    onSelected: (_) => setState(
                      () => _breakdownKind = CategoryKind.expense,
                    ),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text(
                      isKm ? 'ចំណូល' : 'Income',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: _breakdownKind == CategoryKind.income,
                    onSelected: (_) => setState(
                      () => _breakdownKind = CategoryKind.income,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              breakdownAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (err, _) => _InlineErrorCard(
                  error: err,
                  isKm: isKm,
                  onRetry: _refreshAll,
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return GlassContainer(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        isKm
                            ? 'មិនទាន់មានប្រតិបត្តិការក្នុងរយៈពេលនេះទេ។'
                            : 'No transactions in this period yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    );
                  }

                  return GlassContainer(
                    borderRadius: 18,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: items.map((item) {
                        final color = SpendingVisuals.colorFromHex(item.colorHex);
                        final isSelected = _selectedCategoryId == item.categoryId;
                        return InkWell(
                          onTap: () {
                            setState(() {
                              _selectedCategoryId =
                                  isSelected ? null : item.categoryId;
                            });
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            decoration: isSelected
                                ? BoxDecoration(
                                    color: color.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                  )
                                : null,
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 16,
                                      backgroundColor:
                                          color.withValues(alpha: 0.18),
                                      child: Icon(
                                        SpendingVisuals.iconForKey(item.icon),
                                        size: 16,
                                        color: color,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.localizedName(isKm: isKm),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13,
                                            ),
                                          ),
                                          Text(
                                            isKm
                                                ? '${item.txCount} ប្រតិបត្តិការ • ${item.sharePercentDisplay}'
                                                : '${item.txCount} tx • ${item.sharePercentDisplay}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isDark
                                                  ? Colors.white54
                                                  : Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      item.total.formatBanking(locale: locale),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: item.shareRatio,
                                    minHeight: 5,
                                    backgroundColor: isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : Colors.black.withValues(alpha: 0.06),
                                    valueColor:
                                        AlwaysStoppedAnimation<Color>(color),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),

              // Search & Filter Transactions by Category
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      isKm ? 'ប្រតិបត្តិការតាមប្រភេទ' : 'Transactions by Category',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_selectedCategoryId != null)
                    TextButton(
                      onPressed: () =>
                          setState(() => _selectedCategoryId = null),
                      child: Text(isKm ? 'បង្ហាញទាំងអស់' : 'Clear Filter'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
                decoration: InputDecoration(
                  hintText: isKm
                      ? 'ស្វែងរកតាមហាង កំណត់ចំណាំ ឬប្រភេទ...'
                      : 'Search by merchant, note, or category...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 8),

              if (visibleCategories.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(
                            isKm ? 'ទាំងអស់' : 'All',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          selected: _selectedCategoryId == null,
                          onSelected: (_) =>
                              setState(() => _selectedCategoryId = null),
                        ),
                      ),
                      ...visibleCategories.map(
                        (cat) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              cat.localizedName(isKm: isKm),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: _selectedCategoryId == cat.id,
                            onSelected: (_) => setState(
                              () => _selectedCategoryId =
                                  _selectedCategoryId == cat.id ? null : cat.id,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),

              txAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (err, _) => _InlineErrorCard(
                  error: err,
                  isKm: isKm,
                  onRetry: _refreshAll,
                ),
                data: (txs) {
                  if (txs.isEmpty) {
                    return GlassContainer(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(22),
                      child: Text(
                        isKm
                            ? 'រកមិនឃើញប្រតិបត្តិការទេ។'
                            : 'No matching transactions found.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    );
                  }

                  return GlassContainer(
                    borderRadius: 18,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        for (var i = 0; i < txs.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              color: isDark ? Colors.white10 : Colors.black12,
                            ),
                          _CategorizedTxTile(
                            tx: txs[i],
                            locale: locale,
                            isKm: isKm,
                            onTap: txs[i].flowKind.isExcludedFromCashflow
                                ? null
                                : () => _openChangeCategory(
                                      txs[i],
                                      visibleCategories,
                                    ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.value,
    required this.color,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _CashflowBarChart extends StatelessWidget {
  const _CashflowBarChart({required this.buckets});

  final List<CashflowBucket> buckets;

  @override
  Widget build(BuildContext context) {
    final display = buckets.length > 7
        ? buckets.sublist(buckets.length - 7)
        : buckets;
    double maxVal = 1.0;
    for (final b in display) {
      final inc = b.income.minorUnits.toDouble() / 100.0;
      final exp = b.expense.minorUnits.toDouble() / 100.0;
      if (inc > maxVal) maxVal = inc;
      if (exp > maxVal) maxVal = exp;
    }

    return BarChart(
      BarChartData(
        maxY: maxVal * 1.15,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, _) {
                final idx = val.toInt();
                if (idx < 0 || idx >= display.length) return const SizedBox.shrink();
                final raw = display[idx].label;
                final short = raw.length >= 10 ? raw.substring(5) : raw;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    short,
                    style: const TextStyle(fontSize: 9.5, color: Colors.white54),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < display.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 3,
              barRods: [
                BarChartRodData(
                  toY: display[i].income.minorUnits.toDouble() / 100.0,
                  color: const Color(0xFF10B981),
                  width: 7,
                  borderRadius: BorderRadius.circular(3),
                ),
                BarChartRodData(
                  toY: display[i].expense.minorUnits.toDouble() / 100.0,
                  color: const Color(0xFFEF4444),
                  width: 7,
                  borderRadius: BorderRadius.circular(3),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CategorizedTxTile extends StatelessWidget {
  const _CategorizedTxTile({
    required this.tx,
    required this.locale,
    required this.isKm,
    this.onTap,
  });

  final CategorizedTransaction tx;
  final String locale;
  final bool isKm;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final excluded = tx.flowKind.isExcludedFromCashflow;
    final catColor = excluded
        ? const Color(0xFF94A3B8)
        : SpendingVisuals.colorFromHex(tx.categoryColorHex);
    final amtColor = switch (tx.flowKind) {
      TransactionFlowKind.income => const Color(0xFF10B981),
      TransactionFlowKind.expense => const Color(0xFFEF4444),
      _ => isDark ? Colors.white70 : Colors.black54,
    };
    final sign = switch (tx.flowKind) {
      TransactionFlowKind.income => '+',
      TransactionFlowKind.expense => '-',
      _ => '',
    };

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: catColor.withValues(alpha: 0.16),
        child: Icon(
          excluded
              ? (tx.flowKind == TransactionFlowKind.savings
                  ? Icons.savings_outlined
                  : Icons.swap_horiz_rounded)
              : SpendingVisuals.iconForKey(tx.categoryIcon),
          size: 17,
          color: catColor,
        ),
      ),
      title: Text(
        tx.displayTitle(isKm: isKm),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
      subtitle: Text(
        '${tx.categoryLabel(isKm: isKm)} • ${DateFormat.MMMd(locale).format(tx.createdAt.toLocal())}${!excluded ? (tx.isManualCategory ? ' • Manual' : ' • Auto') : ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          color: isDark ? Colors.white54 : Colors.black54,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$sign${tx.amount.formatBanking(locale: locale)}',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: amtColor,
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.edit_outlined,
              size: 14,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ],
        ],
      ),
    );
  }
}

class _InlineErrorCard extends StatelessWidget {
  const _InlineErrorCard({
    required this.error,
    required this.isKm,
    required this.onRetry,
  });

  final Object error;
  final bool isKm;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final err = error;
    final isOffline =
        err is SpendingFailure && err.code == SpendingFailureCode.network;
    final message = err is SpendingFailure
        ? err.localizedMessage(isKm: isKm)
        : (isKm ? 'មិនអាចទាញទិន្នន័យបានទេ។' : 'Failed to load data.');

    return GlassContainer(
      borderRadius: 18,
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Icon(
            isOffline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
            size: 36,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: onRetry,
            child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
          ),
        ],
      ),
    );
  }
}

