import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/analytics/presentation/analytics_providers.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:demo_bank_app/features/banking_suite/domain/mono_red_tokens.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/dashboard/presentation/widgets/monthly_summary_card.dart';
import 'package:demo_bank_app/features/history/presentation/transaction_detail_screen.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  Future<void> _showSetBudgetDialog(
    BuildContext context,
    WidgetRef ref,
    CurrencyCode currency,
    Money currentLimit,
    String localeCode,
  ) async {
    final isKm = localeCode == 'km';
    final controller = TextEditingController(text: currentLimit.toDecimalString());
    final confirmed = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MonoRedTokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MonoRedTokens.cardRadius),
          side: const BorderSide(color: MonoRedTokens.border),
        ),
        title: Text(
          isKm
              ? 'កំណត់ថវិកាប្រចាំខែ (${currency.code})'
              : 'Set Monthly Budget (${currency.code})',
          style: const TextStyle(
            color: MonoRedTokens.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(
            color: MonoRedTokens.textPrimary,
            fontFeatures: MonoRedTokens.tabularNums,
          ),
          decoration: InputDecoration(
            labelText: isKm ? 'ចំនួនទឹកប្រាក់អតិបរមា' : 'Budget limit amount',
            labelStyle: const TextStyle(color: MonoRedTokens.textSecondary),
            prefixText: '${currency.symbol} ',
            prefixStyle: const TextStyle(color: MonoRedTokens.accentRed),
            filled: true,
            fillColor: MonoRedTokens.surfaceElevated,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(MonoRedTokens.inputRadius),
              borderSide: const BorderSide(color: MonoRedTokens.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(MonoRedTokens.inputRadius),
              borderSide: const BorderSide(color: MonoRedTokens.accentRed),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              isKm ? 'បោះបង់' : 'Cancel',
              style: const TextStyle(color: MonoRedTokens.textSecondary),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: MonoRedTokens.accentRed,
              foregroundColor: MonoRedTokens.onAccentRed,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(MonoRedTokens.buttonRadius),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(isKm ? 'រក្សាទុក' : 'Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (confirmed == null || confirmed.isEmpty) return;
    try {
      final parsed = Money.parse(confirmed, currency);
      if (parsed.minorUnits > BigInt.zero) {
        await ref
            .read(analyticsBudgetLimitProvider.notifier)
            .setLimit(currency, parsed);
      }
    } catch (_) {}
  }

  Future<void> _triggerExport(
    BuildContext context,
    WidgetRef ref,
    AnalyticsData data,
    SuiteExportFormat format,
    String localeCode,
  ) async {
    final isKm = localeCode == 'km';
    final res = await ref.read(analyticsExportJobProvider.notifier).exportReport(
          data: data,
          format: format,
          localeCode: localeCode,
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: MonoRedTokens.surfaceElevated,
        content: Text(
          res.status == SuiteExportJobStatus.ready
              ? (isKm
                  ? 'បានទាញយករបាយការណ៍ ${format.wireValue} រួចរាល់!'
                  : '${format.wireValue} report ready!')
              : (isKm
                  ? 'មិនអាចទាញយក ${format.wireValue} បានទេ'
                  : 'Failed to export ${format.wireValue}'),
          style: const TextStyle(color: MonoRedTokens.textPrimary),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final localeCode = ref.watch(localeProvider).languageCode;
    final isKm = localeCode == 'km';
    final accountsAsync = ref.watch(accountsProvider);
    final selectedAccount = ref.watch(selectedAccountProvider);
    final period = ref.watch(analyticsPeriodProvider);
    final selectedYear = ref.watch(analyticsYearProvider);
    final selectedWeek = ref.watch(analyticsSelectedWeekProvider);
    final selectedCategoryId = ref.watch(analyticsSelectedCategoryProvider);
    final exportJob = ref.watch(analyticsExportJobProvider);
    final dataAsync = ref.watch(analyticsDataProvider);
    final currentYear = DateTime.now().year;

    return Scaffold(
      backgroundColor: MonoRedTokens.background,
      appBar: AppBar(
        backgroundColor: MonoRedTokens.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: MonoRedTokens.textPrimary,
            size: 20,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          l10n.analyticsTitle,
          style: const TextStyle(
            color: MonoRedTokens.textPrimary,
            fontSize: MonoRedTokens.titleSize,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: false,
        actions: [
          if (dataAsync.asData?.value != null)
            PopupMenuButton<SuiteExportFormat>(
              tooltip: isKm ? 'ទាញយករបាយការណ៍' : 'Export Report',
              color: MonoRedTokens.surfaceElevated,
              icon: exportJob?.status == SuiteExportJobStatus.generating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: MonoRedTokens.accentRed,
                      ),
                    )
                  : const Icon(
                      Icons.ios_share_rounded,
                      color: MonoRedTokens.textPrimary,
                    ),
              onSelected: (fmt) => _triggerExport(
                context,
                ref,
                dataAsync.asData!.value,
                fmt,
                localeCode,
              ),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: SuiteExportFormat.pdf,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf_rounded,
                        color: MonoRedTokens.accentRed,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isKm ? 'ទាញយករបាយការណ៍ (PDF)' : 'Export PDF',
                        style: const TextStyle(color: MonoRedTokens.textPrimary),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: SuiteExportFormat.csv,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.table_chart_outlined,
                        color: MonoRedTokens.textPrimary,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isKm ? 'ទាញយករបាយការណ៍ (CSV)' : 'Export CSV',
                        style: const TextStyle(color: MonoRedTokens.textPrimary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          IconButton(
            tooltip: isKm ? 'ចំណូល & ចំណាយតាមប្រភេទ' : 'Categories & Cashflow',
            icon: const Icon(
              Icons.category_outlined,
              color: MonoRedTokens.textPrimary,
            ),
            onPressed: () => context.push(AppRoutes.spending),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: MonoRedTokens.accentRed,
          backgroundColor: MonoRedTokens.surfaceElevated,
          onRefresh: () async {
            ref.invalidate(monthlySummaryProvider);
            ref.invalidate(analyticsDataProvider);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              MonoRedTokens.screenPadding,
              8,
              MonoRedTokens.screenPadding,
              32,
            ),
            children: [
              // Period Tabs + Year Pill
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _MonoPeriodPill(
                      label: l10n.periodThisMonth,
                      isSelected: period == AnalyticsPeriod.thisMonth,
                      onTap: () => ref
                          .read(analyticsPeriodProvider.notifier)
                          .select(AnalyticsPeriod.thisMonth),
                    ),
                    const SizedBox(width: 8),
                    _MonoPeriodPill(
                      label: l10n.periodLast3Months,
                      isSelected: period == AnalyticsPeriod.last3Months,
                      onTap: () => ref
                          .read(analyticsPeriodProvider.notifier)
                          .select(AnalyticsPeriod.last3Months),
                    ),
                    const SizedBox(width: 8),
                    _MonoPeriodPill(
                      label: l10n.periodAllTime,
                      isSelected: period == AnalyticsPeriod.allTime,
                      onTap: () => ref
                          .read(analyticsPeriodProvider.notifier)
                          .select(AnalyticsPeriod.allTime),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: MonoRedTokens.surface,
                        borderRadius:
                            BorderRadius.circular(MonoRedTokens.pillRadius),
                        border: Border.all(color: MonoRedTokens.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: selectedYear,
                          dropdownColor: MonoRedTokens.surfaceElevated,
                          isDense: true,
                          style: const TextStyle(
                            color: MonoRedTokens.textPrimary,
                            fontSize: MonoRedTokens.captionSize,
                            fontWeight: FontWeight.w700,
                            fontFeatures: MonoRedTokens.tabularNums,
                          ),
                          items: [
                            for (var y = currentYear; y >= currentYear - 2; y--)
                              DropdownMenuItem(value: y, child: Text('$y')),
                          ],
                          onChanged: (y) {
                            if (y != null) {
                              ref.read(analyticsYearProvider.notifier).select(y);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MonoRedTokens.sectionGap),

              // Currency Switch
              if ((accountsAsync.asData?.value.length ?? 0) > 1) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final acc in accountsAsync.asData!.value) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text(
                            '${acc.currency.code} (${acc.currency.symbol})',
                            style: TextStyle(
                              color: selectedAccount?.id == acc.id
                                  ? MonoRedTokens.onAccentWhite
                                  : MonoRedTokens.textSecondary,
                              fontWeight: FontWeight.w700,
                              fontSize: MonoRedTokens.captionSize,
                            ),
                          ),
                          selected: selectedAccount?.id == acc.id,
                          selectedColor: MonoRedTokens.accentWhite,
                          backgroundColor: MonoRedTokens.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(MonoRedTokens.pillRadius),
                          ),
                          side: BorderSide(
                            color: selectedAccount?.id == acc.id
                                ? MonoRedTokens.accentWhite
                                : MonoRedTokens.border,
                          ),
                          onSelected: (_) {
                            ref
                                .read(selectedAccountIdProvider.notifier)
                                .select(acc.id);
                          },
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: MonoRedTokens.sectionGap),
              ],

              // Active week / category filter chips
              if (selectedWeek != null || selectedCategoryId != null) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (selectedWeek != null)
                      InputChip(
                        label: Text(
                          isKm ? 'សប្តាហ៍ $selectedWeek' : 'Week $selectedWeek',
                          style: const TextStyle(
                            color: MonoRedTokens.onAccentRed,
                            fontSize: MonoRedTokens.captionSize,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        backgroundColor: MonoRedTokens.accentRed,
                        deleteIconColor: MonoRedTokens.onAccentRed,
                        onDeleted: () => ref
                            .read(analyticsSelectedWeekProvider.notifier)
                            .clear(),
                      ),
                    if (selectedCategoryId != null)
                      InputChip(
                        label: Text(
                          isKm
                              ? (kAnalyticsCategoryMetas[selectedCategoryId]
                                      ?.nameKh ??
                                  selectedCategoryId)
                              : (kAnalyticsCategoryMetas[selectedCategoryId]
                                      ?.nameEn ??
                                  selectedCategoryId),
                          style: const TextStyle(
                            color: MonoRedTokens.onAccentRed,
                            fontSize: MonoRedTokens.captionSize,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        backgroundColor: MonoRedTokens.accentRed,
                        deleteIconColor: MonoRedTokens.onAccentRed,
                        onDeleted: () => ref
                            .read(analyticsSelectedCategoryProvider.notifier)
                            .clear(),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              dataAsync.when(
                loading: () => const SizedBox(
                  height: 220,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: MonoRedTokens.accentRed,
                    ),
                  ),
                ),
                error: (err, _) => _MonoSurfaceCard(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      err.toString(),
                      style: const TextStyle(color: MonoRedTokens.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                data: (data) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // KPI Summary Grid: 2-column-top-plus-full-bottom
                      Row(
                        children: [
                          Expanded(
                            child: _MonoStatCard(
                              title: l10n.totalSpentLabel,
                              amount: data.totalSpent.format(locale: localeCode),
                              accent: MonoRedTokens.accentRed,
                              icon: Icons.arrow_outward_rounded,
                            ),
                          ),
                          const SizedBox(width: MonoRedTokens.itemGap),
                          Expanded(
                            child: _MonoStatCard(
                              title: l10n.totalReceivedLabel,
                              amount:
                                  data.totalReceived.format(locale: localeCode),
                              accent: MonoRedTokens.textPrimary,
                              icon: Icons.south_west_rounded,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: MonoRedTokens.itemGap),

                      // Net Flow card + expenseChangePercentVsPrev + Monthly Budget Progress
                      _MonoSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor:
                                      data.netChange.minorUnits >= BigInt.zero
                                          ? MonoRedTokens.surfaceElevated
                                          : MonoRedTokens.accentRedSoft,
                                  child: Icon(
                                    Icons.account_balance_wallet_outlined,
                                    size: 18,
                                    color:
                                        data.netChange.minorUnits >= BigInt.zero
                                            ? MonoRedTokens.textPrimary
                                            : MonoRedTokens.accentRed,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.netBalanceLabel,
                                        style: const TextStyle(
                                          color: MonoRedTokens.textSecondary,
                                          fontSize: MonoRedTokens.captionSize,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          data.netChange
                                              .format(locale: localeCode),
                                          style: TextStyle(
                                            color: data.netChange.minorUnits >=
                                                    BigInt.zero
                                                ? MonoRedTokens.textPrimary
                                                : MonoRedTokens.accentRed,
                                            fontSize:
                                                MonoRedTokens.cardAmountSize,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures:
                                                MonoRedTokens.tabularNums,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (data.expenseChangePercentVsPrev != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: MonoRedTokens.accentRedSoft,
                                      borderRadius: BorderRadius.circular(
                                        MonoRedTokens.pillRadius,
                                      ),
                                    ),
                                    child: Text(
                                      '${data.expenseChangePercentVsPrev! >= 0 ? '+' : ''}${data.expenseChangePercentVsPrev!.toStringAsFixed(1)}%',
                                      style: const TextStyle(
                                        color: MonoRedTokens.accentRed,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: MonoRedTokens.tabularNums,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (data.monthlyBudget != null) ...[
                              const SizedBox(height: 14),
                              const Divider(
                                height: 1,
                                color: MonoRedTokens.border,
                              ),
                              const SizedBox(height: 12),
                              _MonthlyBudgetInline(
                                budget: data.monthlyBudget!,
                                localeCode: localeCode,
                                onEditLimit: () {
                                  final curLimitMinor = ref
                                          .read(analyticsBudgetLimitProvider)
                                          .asData
                                          ?.value[data.currency] ??
                                      (data.currency == CurrencyCode.usd
                                          ? BigInt.from(50000)
                                          : BigInt.from(200000000));
                                  _showSetBudgetDialog(
                                    context,
                                    ref,
                                    data.currency,
                                    Money.fromMinorUnits(
                                      curLimitMinor,
                                      data.currency,
                                    ),
                                    localeCode,
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: MonoRedTokens.sectionGap),

                      // Interactive Monthly Summary Card (Mono-Red Bars + Bar Tap Filter)
                      MonthlySummaryCard(
                        localeCode: localeCode,
                        selectedWeek: selectedWeek,
                        monoRedMode: true,
                        onWeekTap: (weekLabel) => ref
                            .read(analyticsSelectedWeekProvider.notifier)
                            .toggle(weekLabel),
                      ),
                      const SizedBox(height: MonoRedTokens.sectionGap),

                      // Weekly W1..W5 Interactive Filter Strip
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final wk in data.weeklySeries) ...[
                              _WeekSelectorChip(
                                point: wk,
                                isSelected: selectedWeek == wk.weekLabel,
                                onTap: () => ref
                                    .read(analyticsSelectedWeekProvider.notifier)
                                    .toggle(wk.weekLabel),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: MonoRedTokens.sectionGap),

                      // Spending by Category
                      if (data.categories.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Text(
                            isKm
                                ? 'ចំណាយតាមប្រភេទ'
                                : 'Spending by Category',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: MonoRedTokens.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: MonoRedTokens.itemGap),
                        _MonoSurfaceCard(
                          child: Column(
                            children: [
                              for (var i = 0; i < data.categories.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 14,
                                    color: MonoRedTokens.border,
                                  ),
                                _CategoryBreakdownRow(
                                  category: data.categories[i],
                                  isSelected: selectedCategoryId ==
                                      data.categories[i].id,
                                  localeCode: localeCode,
                                  onTap: () => ref
                                      .read(analyticsSelectedCategoryProvider
                                          .notifier)
                                      .toggle(data.categories[i].id),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: MonoRedTokens.sectionGap),
                      ],

                      // Daily Spending Bar Chart Section
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          l10n.monthlyOverviewLabel,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: MonoRedTokens.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: MonoRedTokens.itemGap),
                      _MonoSurfaceCard(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                        child: SizedBox(
                          height: 190,
                          child: _SpendingBarChart(
                            dailySpending: data.dailySpending,
                            currency: data.currency,
                            localeCode: localeCode,
                          ),
                        ),
                      ),
                      const SizedBox(height: MonoRedTokens.sectionGap),

                      // Filtered Transactions Section
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          l10n.recentTransactionsTitle,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: MonoRedTokens.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: MonoRedTokens.itemGap),

                      if (data.transactions.isEmpty)
                        _MonoSurfaceCard(
                          padding: const EdgeInsets.all(28),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.receipt_long_outlined,
                                  size: 38,
                                  color: MonoRedTokens.textMuted,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  l10n.noSpendingData,
                                  style: const TextStyle(
                                    color: MonoRedTokens.textSecondary,
                                    fontSize: MonoRedTokens.bodySize,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        _MonoSurfaceCard(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              for (var idx = 0;
                                  idx < data.transactions.length;
                                  idx++) ...[
                                if (idx > 0)
                                  const Divider(
                                    color: MonoRedTokens.border,
                                    height: 1,
                                  ),
                                _AnalyticsTxRow(
                                  tx: data.transactions[idx],
                                  activeAccountId: selectedAccount?.id,
                                  localeCode: localeCode,
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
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

class _MonoSurfaceCard extends StatelessWidget {
  const _MonoSurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.all(MonoRedTokens.cardPadding),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: MonoRedTokens.surface,
        borderRadius: BorderRadius.circular(MonoRedTokens.cardRadius),
        border: Border.all(color: MonoRedTokens.border),
      ),
      child: child,
    );
  }
}

class _MonoStatCard extends StatelessWidget {
  const _MonoStatCard({
    required this.title,
    required this.amount,
    required this.accent,
    required this.icon,
  });

  final String title;
  final String amount;
  final Color accent;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final isRed = accent == MonoRedTokens.accentRed;
    return _MonoSurfaceCard(
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: isRed
                ? MonoRedTokens.accentRedSoft
                : MonoRedTokens.surfaceElevated,
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: MonoRedTokens.textSecondary,
                    fontSize: MonoRedTokens.captionSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    amount,
                    maxLines: 1,
                    style: const TextStyle(
                      color: MonoRedTokens.textPrimary,
                      fontSize: MonoRedTokens.cardAmountSize,
                      fontWeight: FontWeight.w700,
                      fontFeatures: MonoRedTokens.tabularNums,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthlyBudgetInline extends StatelessWidget {
  const _MonthlyBudgetInline({
    required this.budget,
    required this.localeCode,
    required this.onEditLimit,
  });

  final MonthlyBudgetSnapshot budget;
  final String localeCode;
  final VoidCallback onEditLimit;

  @override
  Widget build(BuildContext context) {
    final isKm = localeCode == 'km';
    final usedRatio = budget.limit.amount > 0
        ? (budget.spent.amount / budget.limit.amount).clamp(0.0, 1.0)
        : 0.0;
    final barColor = usedRatio >= 0.75
        ? MonoRedTokens.accentRed
        : MonoRedTokens.textPrimary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isKm ? 'ថវិកាចំណាយប្រចាំខែ' : 'Monthly Spending Budget',
                style: const TextStyle(
                  color: MonoRedTokens.textSecondary,
                  fontSize: MonoRedTokens.captionSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: onEditLimit,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(
                Icons.edit_outlined,
                size: 13,
                color: MonoRedTokens.textPrimary,
              ),
              label: Text(
                isKm ? 'កែសម្រួល' : 'Edit',
                style: const TextStyle(
                  color: MonoRedTokens.textPrimary,
                  fontSize: MonoRedTokens.captionSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: usedRatio,
            minHeight: 7,
            backgroundColor: MonoRedTokens.surfaceElevated,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${budget.spent.formatted ?? budget.spent.amount.toStringAsFixed(2)} / ${budget.limit.formatted ?? budget.limit.amount.toStringAsFixed(2)}',
              style: const TextStyle(
                color: MonoRedTokens.textSecondary,
                fontSize: MonoRedTokens.captionSize,
                fontFeatures: MonoRedTokens.tabularNums,
              ),
            ),
            Text(
              isKm
                  ? 'នៅសល់ ${budget.remainingPercent.toStringAsFixed(0)}%'
                  : '${budget.remainingPercent.toStringAsFixed(0)}% left',
              style: TextStyle(
                color: barColor,
                fontSize: MonoRedTokens.captionSize,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _WeekSelectorChip extends StatelessWidget {
  const _WeekSelectorChip({
    required this.point,
    required this.isSelected,
    required this.onTap,
  });

  final WeeklySeriesPoint point;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? MonoRedTokens.accentRed
              : MonoRedTokens.surface,
          borderRadius: BorderRadius.circular(MonoRedTokens.pillRadius),
          border: Border.all(
            color: isSelected
                ? MonoRedTokens.accentRed
                : MonoRedTokens.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              point.weekLabel,
              style: TextStyle(
                color: isSelected
                    ? MonoRedTokens.onAccentRed
                    : MonoRedTokens.textPrimary,
                fontSize: MonoRedTokens.captionSize,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (point.startDate != null && point.endDate != null) ...[
              const SizedBox(width: 5),
              Text(
                '${point.startDate!.substring(8)}-${point.endDate!.substring(8)}',
                style: TextStyle(
                  color: isSelected
                      ? MonoRedTokens.onAccentRed.withValues(alpha: 0.85)
                      : MonoRedTokens.textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryBreakdownRow extends StatelessWidget {
  const _CategoryBreakdownRow({
    required this.category,
    required this.isSelected,
    required this.localeCode,
    required this.onTap,
  });

  final AnalyticsCategoryBreakdown category;
  final bool isSelected;
  final String localeCode;
  final VoidCallback onTap;

  IconData _iconForKey(String key) => switch (key) {
        'swap_horiz' => Icons.swap_horiz_rounded,
        'qr_code' => Icons.qr_code_2_rounded,
        'receipt_long' => Icons.receipt_long_rounded,
        'phone_android' => Icons.phone_android_rounded,
        _ => Icons.category_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final label = localeCode == 'km' ? category.nameKh : category.nameEn;
    final barColor = isSelected || category.id == 'khqr' || category.id == 'bills'
        ? MonoRedTokens.accentRed
        : MonoRedTokens.textPrimary;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? MonoRedTokens.accentRedSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: MonoRedTokens.surfaceElevated,
                  child: Icon(
                    _iconForKey(category.iconKey),
                    size: 16,
                    color: barColor,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: MonoRedTokens.textPrimary,
                          fontSize: MonoRedTokens.compactAmountSize,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${category.transactionCount} ${localeCode == 'km' ? 'ប្រតិបត្តិការ' : 'txns'} • ${category.percentage.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          color: MonoRedTokens.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  category.amount.formatted ??
                      category.amount.amount.toStringAsFixed(2),
                  style: const TextStyle(
                    color: MonoRedTokens.textPrimary,
                    fontSize: MonoRedTokens.compactAmountSize,
                    fontWeight: FontWeight.w700,
                    fontFeatures: MonoRedTokens.tabularNums,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (category.percentage / 100.0).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: MonoRedTokens.surfaceElevated,
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonoPeriodPill extends StatelessWidget {
  const _MonoPeriodPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? MonoRedTokens.accentWhite
              : MonoRedTokens.surface,
          borderRadius: BorderRadius.circular(MonoRedTokens.pillRadius),
          border: Border.all(
            color: isSelected
                ? MonoRedTokens.accentWhite
                : MonoRedTokens.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: MonoRedTokens.captionSize,
            fontWeight: FontWeight.w700,
            color: isSelected
                ? MonoRedTokens.onAccentWhite
                : MonoRedTokens.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SpendingBarChart extends StatelessWidget {
  const _SpendingBarChart({
    required this.dailySpending,
    required this.currency,
    required this.localeCode,
  });

  final Map<DateTime, Money> dailySpending;
  final CurrencyCode currency;
  final String localeCode;

  @override
  Widget build(BuildContext context) {
    if (dailySpending.isEmpty) {
      return Center(
        child: Text(
          localeCode == 'km'
              ? 'មិនទាន់មានកំណត់ត្រាចំណាយ'
              : 'No expenditures recorded',
          style: const TextStyle(
            color: MonoRedTokens.textMuted,
            fontSize: MonoRedTokens.captionSize,
          ),
        ),
      );
    }

    final sortedDates = dailySpending.keys.toList()..sort();
    final recentDates = sortedDates.length > 7
        ? sortedDates.sublist(sortedDates.length - 7)
        : sortedDates;

    double maxVal = 0;
    for (final d in recentDates) {
      final money = dailySpending[d];
      final v = money != null ? (money.minorUnits.toInt() / 100.0) : 0.0;
      if (v > maxVal) maxVal = v;
    }
    if (maxVal == 0) maxVal = 10;

    final barGroups = <BarChartGroupData>[];
    for (int i = 0; i < recentDates.length; i++) {
      final date = recentDates[i];
      final money = dailySpending[date];
      final val = money != null ? (money.minorUnits.toInt() / 100.0) : 0.0;
      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: val,
              color: MonoRedTokens.expenseBar,
              width: 14,
              borderRadius: BorderRadius.circular(6),
            ),
          ],
        ),
      );
    }

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxVal * 1.25,
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final date = recentDates[group.x.toInt()];
              final dateStr = DateFormat.MMMd(localeCode).format(date);
              return BarTooltipItem(
                '$dateStr\n${currency.symbol}${rod.toY.toStringAsFixed(2)}',
                const TextStyle(
                  color: MonoRedTokens.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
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
                if (idx < 0 || idx >= recentDates.length) {
                  return const SizedBox.shrink();
                }
                final date = recentDates[idx];
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    DateFormat.E(localeCode).format(date),
                    style: const TextStyle(
                      fontSize: 11,
                      color: MonoRedTokens.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barGroups: barGroups,
      ),
    );
  }
}

class _AnalyticsTxRow extends StatelessWidget {
  const _AnalyticsTxRow({
    required this.tx,
    required this.activeAccountId,
    required this.localeCode,
  });

  final dynamic tx;
  final String? activeAccountId;
  final String localeCode;

  @override
  Widget build(BuildContext context) {
    final isIncoming = tx.isIncomingFor(activeAccountId);
    final amountSign = isIncoming ? '+' : '-';
    final amountColor =
        isIncoming ? MonoRedTokens.textPrimary : MonoRedTokens.accentRed;
    final formattedDate =
        DateFormat.MMMd(localeCode).add_jm().format(tx.createdAt.toLocal());
    final title = tx.effectiveCounterparty;
    final subtitle = (tx.note != null && tx.note!.trim().isNotEmpty)
        ? tx.note!.trim()
        : formattedDate;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TransactionDetailScreen(
              transaction: tx,
              currentAccountId: activeAccountId,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: isIncoming
                  ? MonoRedTokens.surfaceElevated
                  : MonoRedTokens.accentRedSoft,
              child: Icon(
                isIncoming ? Icons.south_west_rounded : Icons.north_east_rounded,
                size: 16,
                color: isIncoming
                    ? MonoRedTokens.textPrimary
                    : MonoRedTokens.accentRed,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: MonoRedTokens.textPrimary,
                      fontSize: MonoRedTokens.bodySize,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: MonoRedTokens.textSecondary,
                      fontSize: MonoRedTokens.captionSize,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$amountSign${tx.amount.format(locale: localeCode)}',
              style: TextStyle(
                color: amountColor,
                fontWeight: FontWeight.w700,
                fontSize: MonoRedTokens.bodySize,
                fontFeatures: MonoRedTokens.tabularNums,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
