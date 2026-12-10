import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/core/widgets/apple_ui.dart';
import 'package:demo_bank_app/features/analytics/presentation/analytics_providers.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = TextEditingController(text: currentLimit.toDecimalString());
    final confirmed = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor:
            isDark ? AppleColors.groupedSurfaceDark : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppleColors.hairline(ctx)),
        ),
        title: Text(
          isKm
              ? 'កំណត់ថវិកាប្រចាំខែ (${currency.code})'
              : 'Set Monthly Budget (${currency.code})',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontFeatures: AppleColors.tabularNums),
          decoration: InputDecoration(
            labelText: isKm ? 'ចំនួនទឹកប្រាក់អតិបរមា' : 'Budget limit amount',
            prefixText: '${currency.symbol} ',
            prefixStyle: const TextStyle(
              color: AppleColors.blue,
              fontWeight: FontWeight.w600,
            ),
            filled: true,
            fillColor: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : AppleColors.groupedBackgroundLight,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: AppleColors.hairline(ctx)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppleColors.blue, width: 1.5),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: TextButton.styleFrom(foregroundColor: AppleColors.blue),
            child: Text(isKm ? 'បោះបង់' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppleColors.blue,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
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
        behavior: SnackBarBehavior.floating,
        content: Text(
          res.status == SuiteExportJobStatus.ready
              ? (isKm
                  ? 'បានទាញយករបាយការណ៍ ${format.wireValue} រួចរាល់!'
                  : '${format.wireValue} report ready!')
              : (isKm
                  ? 'មិនអាចទាញយក ${format.wireValue} បានទេ'
                  : 'Failed to export ${format.wireValue}'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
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

    final accounts = accountsAsync.asData?.value ?? const [];

    return Scaffold(
      backgroundColor: AppleColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        titleSpacing: 4,
        title: Text(
          l10n.analyticsTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: false,
        actions: [
          if (dataAsync.asData?.value != null)
            PopupMenuButton<SuiteExportFormat>(
              tooltip: isKm ? 'ទាញយករបាយការណ៍' : 'Export Report',
              color: isDark
                  ? AppleColors.groupedElevatedDark
                  : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: AppleColors.hairline(context)),
              ),
              icon: exportJob?.status == SuiteExportJobStatus.generating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    )
                  : _NavActionCircle(icon: Icons.ios_share_rounded),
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
                        color: AppleColors.red,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isKm ? 'ទាញយករបាយការណ៍ (PDF)' : 'Export PDF',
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
                        color: AppleColors.blue,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isKm ? 'ទាញយករបាយការណ៍ (CSV)' : 'Export CSV',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          IconButton(
            tooltip: isKm ? 'ចំណូល & ចំណាយតាមប្រភេទ' : 'Categories & Cashflow',
            icon: _NavActionCircle(icon: Icons.category_rounded),
            onPressed: () => context.push(AppRoutes.spending),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppleColors.blue,
          onRefresh: () async {
            ref.invalidate(monthlySummaryProvider);
            ref.invalidate(analyticsDataProvider);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
            children: [
              // Period Tabs + Year Pill
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _ApplePeriodPill(
                      label: l10n.periodThisMonth,
                      isSelected: period == AnalyticsPeriod.thisMonth,
                      onTap: () => ref
                          .read(analyticsPeriodProvider.notifier)
                          .select(AnalyticsPeriod.thisMonth),
                    ),
                    const SizedBox(width: 8),
                    _ApplePeriodPill(
                      label: l10n.periodLast3Months,
                      isSelected: period == AnalyticsPeriod.last3Months,
                      onTap: () => ref
                          .read(analyticsPeriodProvider.notifier)
                          .select(AnalyticsPeriod.last3Months),
                    ),
                    const SizedBox(width: 8),
                    _ApplePeriodPill(
                      label: l10n.periodAllTime,
                      isSelected: period == AnalyticsPeriod.allTime,
                      onTap: () => ref
                          .read(analyticsPeriodProvider.notifier)
                          .select(AnalyticsPeriod.allTime),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppleColors.cardSurface(context),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppleColors.hairline(context),
                          width: 0.7,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: selectedYear,
                          dropdownColor: isDark
                              ? AppleColors.groupedElevatedDark
                              : Colors.white,
                          isDense: true,
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppleColors.tabularNums,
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
              const SizedBox(height: 14),

              // Apple Sliding Currency Switch
              if (accounts.length > 1) ...[
                Center(
                  child: AppleSegmentedControl<String>(
                    compact: true,
                    options: [
                      for (final acc in accounts)
                        (
                          value: acc.id,
                          label: '${acc.currency.code} (${acc.currency.symbol})',
                        ),
                    ],
                    selected: selectedAccount?.id ?? accounts.first.id,
                    onSelected: (id) {
                      ref.read(selectedAccountIdProvider.notifier).select(id);
                    },
                  ),
                ),
                const SizedBox(height: 16),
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
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        backgroundColor: AppleColors.blue,
                        deleteIconColor: Colors.white,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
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
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        backgroundColor: AppleColors.blue,
                        deleteIconColor: Colors.white,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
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
                    child: CircularProgressIndicator.adaptive(),
                  ),
                ),
                error: (err, _) => AppleContentUnavailableCard(
                  icon: Icons.bar_chart_rounded,
                  accentColor: AppleColors.red,
                  title: isKm ? 'មិនអាចផ្ទុកទិន្នន័យបានទេ' : 'Analytics Unavailable',
                  message: err.toString(),
                  actionLabel: isKm ? 'ព្យាយាមម្តងទៀត' : 'Try again',
                  actionIcon: Icons.refresh_rounded,
                  onAction: () => ref.invalidate(analyticsDataProvider),
                ),
                data: (data) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Apple Fitness / Wallet 2-Up Bento Tiles (zero label truncation)
                      Row(
                        children: [
                          Expanded(
                            child: _AppleBentoStatCard(
                              title: l10n.totalSpentLabel,
                              amount: data.totalSpent.format(locale: localeCode),
                              accent: AppleColors.red,
                              icon: Icons.arrow_outward_rounded,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _AppleBentoStatCard(
                              title: l10n.totalReceivedLabel,
                              amount:
                                  data.totalReceived.format(locale: localeCode),
                              accent: AppleColors.green,
                              icon: Icons.south_west_rounded,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Net Flow + Monthly Spending Budget Gauge
                      AppleGroupedCard(
                        blur: isDark,
                        borderRadius: 20,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                AppleIconBadge(
                                  icon: Icons.account_balance_wallet_rounded,
                                  color: data.netChange.minorUnits >= BigInt.zero
                                      ? AppleColors.blue
                                      : AppleColors.red,
                                  size: 36,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.netBalanceLabel,
                                        style: TextStyle(
                                          color:
                                              AppleColors.secondaryText(context),
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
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
                                                ? (isDark
                                                    ? Colors.white
                                                    : Colors.black)
                                                : AppleColors.red,
                                            fontSize: 22,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.4,
                                            fontFeatures: AppleColors.tabularNums,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (data.expenseChangePercentVsPrev != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (data.expenseChangePercentVsPrev! > 0
                                              ? AppleColors.red
                                              : AppleColors.green)
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${data.expenseChangePercentVsPrev! >= 0 ? '+' : ''}${data.expenseChangePercentVsPrev!.toStringAsFixed(1)}%',
                                      style: TextStyle(
                                        color: data.expenseChangePercentVsPrev! >
                                                0
                                            ? AppleColors.red
                                            : AppleColors.green,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: AppleColors.tabularNums,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (data.monthlyBudget != null) ...[
                              const SizedBox(height: 14),
                              const AppleHairlineDivider(),
                              const SizedBox(height: 14),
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
                      const SizedBox(height: 16),

                      // Monthly Summary Card with Apple Income/Expense Semantic Colors
                      MonthlySummaryCard(
                        localeCode: localeCode,
                        selectedWeek: selectedWeek,
                        monoRedMode: false,
                        onWeekTap: (weekLabel) => ref
                            .read(analyticsSelectedWeekProvider.notifier)
                            .toggle(weekLabel),
                      ),
                      const SizedBox(height: 16),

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
                      const SizedBox(height: 20),

                      // Spending by Category
                      if (data.categories.isNotEmpty) ...[
                        AppleSectionHeader(
                          isKm ? 'ចំណាយតាមប្រភេទ' : 'Spending by Category',
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                        ),
                        AppleGroupedCard(
                          blur: isDark,
                          borderRadius: 20,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < data.categories.length; i++) ...[
                                if (i > 0)
                                  const AppleHairlineDivider(indent: 48),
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
                        const SizedBox(height: 20),
                      ],

                      // Daily Spending Bar Chart Section
                      AppleSectionHeader(
                        l10n.monthlyOverviewLabel,
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      ),
                      AppleGroupedCard(
                        blur: isDark,
                        borderRadius: 20,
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
                      const SizedBox(height: 20),

                      // Filtered Transactions Section
                      AppleSectionHeader(
                        l10n.recentTransactionsTitle,
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      ),

                      if (data.transactions.isEmpty)
                        AppleGroupedCard(
                          blur: isDark,
                          borderRadius: 20,
                          padding: const EdgeInsets.all(28),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.receipt_long_rounded,
                                  size: 36,
                                  color: AppleColors.secondaryText(context),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  l10n.noSpendingData,
                                  style: TextStyle(
                                    color: AppleColors.secondaryText(context),
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        AppleGroupedCard(
                          blur: isDark,
                          borderRadius: 20,
                          child: Column(
                            children: [
                              for (var idx = 0;
                                  idx < data.transactions.length;
                                  idx++) ...[
                                if (idx > 0)
                                  const AppleHairlineDivider(indent: 64),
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

class _NavActionCircle extends StatelessWidget {
  const _NavActionCircle({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.black.withValues(alpha: 0.06),
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: 18,
        color: isDark ? Colors.white : Colors.black,
      ),
    );
  }
}

class _AppleBentoStatCard extends StatelessWidget {
  const _AppleBentoStatCard({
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AppleGroupedCard(
      blur: isDark,
      borderRadius: 20,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppleIconBadge(icon: icon, color: accent, size: 32),
          const SizedBox(height: 12),
          SizedBox(
            height: 20,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  maxLines: 1,
                  style: TextStyle(
                    color: AppleColors.secondaryText(context),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amount,
              maxLines: 1,
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                fontFeatures: AppleColors.tabularNums,
              ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final usedRatio = budget.limit.amount > 0
        ? (budget.spent.amount / budget.limit.amount).clamp(0.0, 1.0)
        : 0.0;
    final barColor = usedRatio >= 0.95
        ? AppleColors.red
        : usedRatio >= 0.75
            ? AppleColors.orange
            : AppleColors.green;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isKm ? 'ថវិកាចំណាយប្រចាំខែ' : 'Monthly Spending Budget',
                style: TextStyle(
                  color: AppleColors.secondaryText(context),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            InkWell(
              onTap: onEditLimit,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppleColors.blue.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.edit_rounded,
                      size: 12,
                      color: AppleColors.blue,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isKm ? 'កែសម្រួល' : 'Edit',
                      style: const TextStyle(
                        color: AppleColors.blue,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: usedRatio,
            minHeight: 8,
            backgroundColor: isDark
                ? Colors.white.withValues(alpha: 0.10)
                : const Color(0xFFE5E5EA),
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${budget.spent.formatted ?? budget.spent.amount.toStringAsFixed(2)} / ${budget.limit.formatted ?? budget.limit.amount.toStringAsFixed(2)}',
              style: TextStyle(
                color: AppleColors.secondaryText(context),
                fontSize: 12,
                fontFeatures: AppleColors.tabularNums,
              ),
            ),
            Text(
              isKm
                  ? 'នៅសល់ ${budget.remainingPercent.toStringAsFixed(0)}%'
                  : '${budget.remainingPercent.toStringAsFixed(0)}% left',
              style: TextStyle(
                color: barColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                fontFeatures: AppleColors.tabularNums,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppleColors.blue
              : AppleColors.cardSurface(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected
                ? AppleColors.blue
                : AppleColors.hairline(context),
            width: 0.7,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              point.weekLabel,
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white : Colors.black),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (point.startDate != null && point.endDate != null) ...[
              const SizedBox(width: 5),
              Text(
                '${point.startDate!.substring(8)}-${point.endDate!.substring(8)}',
                style: TextStyle(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.85)
                      : AppleColors.secondaryText(context),
                  fontSize: 10.5,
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

  Color _colorForKey(String key) => switch (key) {
        'swap_horiz' => AppleColors.blue,
        'qr_code' => AppleColors.purple,
        'receipt_long' => AppleColors.orange,
        'phone_android' => AppleColors.green,
        _ => AppleColors.indigo,
      };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = localeCode == 'km' ? category.nameKh : category.nameEn;
    final tint = isSelected ? AppleColors.blue : _colorForKey(category.iconKey);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppleColors.blue.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Row(
              children: [
                AppleIconBadge(
                  icon: _iconForKey(category.iconKey),
                  color: tint,
                  size: 32,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${category.transactionCount} ${localeCode == 'km' ? 'ប្រតិបត្តិការ' : 'txns'} • ${category.percentage.toStringAsFixed(1)}%',
                        style: TextStyle(
                          color: AppleColors.secondaryText(context),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  category.amount.formatted ??
                      category.amount.amount.toStringAsFixed(2),
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppleColors.tabularNums,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (category.percentage / 100.0).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE5E5EA),
                valueColor: AlwaysStoppedAnimation<Color>(tint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApplePeriodPill extends StatelessWidget {
  const _ApplePeriodPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? Colors.white : Colors.black)
              : AppleColors.cardSurface(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : AppleColors.hairline(context),
            width: 0.7,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: isSelected
                ? (isDark ? Colors.black : Colors.white)
                : AppleColors.secondaryText(context),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (dailySpending.isEmpty) {
      return Center(
        child: Text(
          localeCode == 'km'
              ? 'មិនទាន់មានកំណត់ត្រាចំណាយ'
              : 'No expenditures recorded',
          style: TextStyle(
            color: AppleColors.secondaryText(context),
            fontSize: 13,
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
              gradient: const LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [AppleColors.blue, AppleColors.teal],
              ),
              width: 14,
              borderRadius: BorderRadius.circular(7),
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
                TextStyle(
                  color: isDark ? Colors.white : Colors.black,
                  fontWeight: FontWeight.w700,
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
                    style: TextStyle(
                      fontSize: 11,
                      color: AppleColors.secondaryText(context),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isIncoming = tx.isIncomingFor(activeAccountId);
    final amountSign = isIncoming ? '+' : '-';
    final amountColor =
        isIncoming ? AppleColors.green : (isDark ? Colors.white : Colors.black);
    final formattedDate =
        DateFormat.MMMd(localeCode).add_jm().format(tx.createdAt.toLocal());
    final title = tx.effectiveCounterparty;
    final subtitle = (tx.note != null && tx.note!.trim().isNotEmpty)
        ? tx.note!.trim()
        : formattedDate;

    return InkWell(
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            AppleIconBadge(
              icon: isIncoming
                  ? Icons.south_west_rounded
                  : Icons.north_east_rounded,
              color: isIncoming ? AppleColors.green : AppleColors.red,
              size: 36,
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
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppleColors.secondaryText(context),
                      fontSize: 12,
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
                fontSize: 14.5,
                fontFeatures: AppleColors.tabularNums,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
