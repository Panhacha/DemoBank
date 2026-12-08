import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/spending/domain/budget_calculator.dart';
import 'package:demo_bank_app/features/spending/domain/budget_models.dart';
import 'package:demo_bank_app/features/spending/domain/spending_category.dart';
import 'package:demo_bank_app/features/spending/domain/spending_failure.dart';
import 'package:demo_bank_app/features/spending/domain/spending_visuals.dart';
import 'package:demo_bank_app/features/spending/presentation/budget_providers.dart';
import 'package:demo_bank_app/features/spending/presentation/spending_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  CurrencyCode _currency = CurrencyCode.usd;
  late DateTime _month;
  bool _copying = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
    });
  }

  void _refresh() {
    ref.invalidate(budgetOverviewProvider((month: _month, currency: _currency)));
    ref.invalidate(budgetHistoryProvider(_currency));
  }

  Future<void> _copyLastMonth() async {
    if (_copying) return;
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    setState(() => _copying = true);
    try {
      final count = await ref
          .read(budgetRepositoryProvider)
          .copyLastMonthBudgets(targetMonth: _month, currency: _currency);
      _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: count > 0
                ? const Color(0xFF10B981)
                : const Color(0xFF64748B),
            content: Text(
              count > 0
                  ? (isKm
                      ? 'បានចម្លងថវិកា $count ពីខែមុនជោគជ័យ!'
                      : 'Copied $count budget(s) from last month!')
                  : (isKm
                      ? 'មិនមានថវិកាថ្មីសម្រាប់ចម្លងពីខែមុនទេ។'
                      : 'No new budgets found from last month to copy.'),
            ),
          ),
        );
    } on SpendingFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.localizedMessage(isKm: isKm))),
      );
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  Future<void> _openBudgetEditor({
    BudgetStatusItem? existing,
    required List<SpendingCategory> expenseCategories,
  }) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BudgetEditorSheet(
        month: _month,
        currency: _currency,
        existing: existing,
        expenseCategories: expenseCategories,
        onSave: ({
          required Money limit,
          String? categoryId,
          required int alertPercent,
          required bool rollover,
        }) {
          return ref.read(budgetRepositoryProvider).upsertBudget(
                month: _month,
                currency: _currency,
                limit: limit,
                categoryId: categoryId,
                alertPercent: alertPercent,
                rollover: rollover,
              );
        },
      ),
    );
    if (saved == true && mounted) {
      _refresh();
    }
  }

  Future<void> _deleteBudget(BudgetStatusItem item) async {
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isKm ? 'លុបថវិកានេះ?' : 'Delete Budget?'),
        content: Text(
          isKm
              ? 'តើអ្នកចង់លុបថវិកា "${item.localizedTitle(isKm: isKm)}" សម្រាប់ខែនេះមែនទេ?'
              : 'Remove "${item.localizedTitle(isKm: isKm)}" for this month?',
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

    try {
      await ref.read(budgetRepositoryProvider).deleteBudget(item.id);
      _refresh();
    } on SpendingFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.localizedMessage(isKm: isKm))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final overviewAsync = ref.watch(
      budgetOverviewProvider((month: _month, currency: _currency)),
    );
    final categoriesAsync = ref.watch(spendingCategoriesProvider(false));
    final expenseCategories = (categoriesAsync.asData?.value ?? const [])
        .where((c) => c.kind == CategoryKind.expense)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'ថវិកាប្រចាំខែ' : 'Monthly Budgets'),
        actions: [
          IconButton(
            tooltip: isKm ? 'ប្រវត្តិថវិកា' : 'Budget History',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.push(
              AppRoutes.budgetHistory,
              extra: _currency,
            ),
          ),
          IconButton(
            tooltip: isKm ? 'បន្ថែមថវិកា' : 'Add Budget',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _openBudgetEditor(
              expenseCategories: expenseCategories,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              // Month selector + Currency toggle
              Row(
                children: [
                  Expanded(
                    child: GlassContainer(
                      borderRadius: 14,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_left_rounded),
                            onPressed: () => _shiftMonth(-1),
                          ),
                          Flexible(
                            child: Text(
                              DateFormat.yMMMM(locale).format(_month),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right_rounded),
                            onPressed: () => _shiftMonth(1),
                          ),
                        ],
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
              const SizedBox(height: 14),

              overviewAsync.when(
                loading: () => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: const Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) {
                  final isOffline = err is SpendingFailure &&
                      err.code == SpendingFailureCode.network;
                  return GlassContainer(
                    borderRadius: 18,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Icon(
                          isOffline
                              ? Icons.wifi_off_rounded
                              : Icons.error_outline_rounded,
                          size: 40,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          err is SpendingFailure
                              ? err.localizedMessage(isKm: isKm)
                              : (isKm
                                  ? 'មិនអាចផ្ទុកថវិកាបានទេ។'
                                  : 'Failed to load budgets.'),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: _refresh,
                          child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
                        ),
                      ],
                    ),
                  );
                },
                data: (items) {
                  if (items.isEmpty) {
                    return GlassContainer(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 52,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            isKm
                                ? 'មិនទាន់មានថវិកាសម្រាប់ខែនេះទេ'
                                : 'No Budgets Set for This Month',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isKm
                                ? 'កំណត់ថវិកាសរុប ឬតាមប្រភេទចំណាយ ដើម្បីតាមដានចំណាយប្រចាំថ្ងៃ និងទទួលការជូនដំណឹងពេលជិតលើស (80% / 100%)។'
                                : 'Set an overall or per-category budget to get daily spending allowances and 80% / 100% alerts.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () => _openBudgetEditor(
                                expenseCategories: expenseCategories,
                              ),
                              icon: const Icon(Icons.add_rounded),
                              label: Text(
                                isKm ? 'កំណត់ថវិកាថ្មី' : 'Set Monthly Budget',
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _copying ? null : _copyLastMonth,
                              icon: _copying
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.content_copy_rounded, size: 17),
                              label: Text(
                                isKm
                                    ? 'ចម្លងថវិកាពីខែមុន'
                                    : "Copy Last Month's Budgets",
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final overall =
                      items.where((b) => b.isOverall).firstOrNull;
                  final perCategory =
                      items.where((b) => !b.isOverall).toList();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (overall != null) ...[
                        _BudgetCard(
                          item: overall,
                          locale: locale,
                          isKm: isKm,
                          isHero: true,
                          onEdit: () => _openBudgetEditor(
                            existing: overall,
                            expenseCategories: expenseCategories,
                          ),
                          onDelete: () => _deleteBudget(overall),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Action row: Copy last month + History
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _copying ? null : _copyLastMonth,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 42),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              icon: const Icon(Icons.content_copy_rounded, size: 15),
                              label: Text(
                                isKm ? 'ចម្លងខែមុន' : 'Copy Last Month',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => context.push(
                                AppRoutes.budgetHistory,
                                extra: _currency,
                              ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 42),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              icon: const Icon(Icons.history_rounded, size: 16),
                              label: Text(
                                isKm ? 'ប្រវត្តិថវិកា' : 'History',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      if (perCategory.isNotEmpty) ...[
                        Text(
                          isKm
                              ? 'ថវិកាតាមប្រភេទ (${perCategory.length})'
                              : 'Category Budgets (${perCategory.length})',
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        ...perCategory.map(
                          (b) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _BudgetCard(
                              item: b,
                              locale: locale,
                              isKm: isKm,
                              isHero: false,
                              onEdit: () => _openBudgetEditor(
                                existing: b,
                                expenseCategories: expenseCategories,
                              ),
                              onDelete: () => _deleteBudget(b),
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 4),
                      FilledButton.icon(
                        onPressed: () => _openBudgetEditor(
                          expenseCategories: expenseCategories,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(
                          isKm ? 'បន្ថែមថវិកាថ្មី' : 'Add Budget',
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

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.item,
    required this.locale,
    required this.isKm,
    required this.isHero,
    required this.onEdit,
    required this.onDelete,
  });

  final BudgetStatusItem item;
  final String locale;
  final bool isKm;
  final bool isHero;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  static Color _healthColor(BudgetHealthLevel level) {
    return switch (level) {
      BudgetHealthLevel.healthy => const Color(0xFF10B981), // Emerald
      BudgetHealthLevel.warning => const Color(0xFF38BDF8), // Sky Blue Alert
      BudgetHealthLevel.exceeded => const Color(0xFFEF4444), // Coral Red
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final health = BudgetCalculator.healthLevel(
      spentMinor: item.spent.minorUnits,
      effectiveLimitMinor: item.effectiveLimit.minorUnits,
      alertPercent: item.alertPercent,
    );
    final barColor = _healthColor(health);
    final usedPct = BudgetCalculator.usedPercent(
      spentMinor: item.spent.minorUnits,
      effectiveLimitMinor: item.effectiveLimit.minorUnits,
    );
    final ratio = BudgetCalculator.progressRatio(
      spentMinor: item.spent.minorUnits,
      effectiveLimitMinor: item.effectiveLimit.minorUnits,
    );
    final dailyAllowance = BudgetCalculator.computeDailyAllowance(
      remaining: item.remaining,
      month: item.month,
    );
    final daysLeft = BudgetCalculator.remainingDaysInMonth(month: item.month);
    final overAmount = item.remaining.minorUnits < BigInt.zero
        ? Money.fromMinorUnits(-item.remaining.minorUnits, item.currency)
        : null;

    return GlassContainer(
      borderRadius: isHero ? 22 : 18,
      hasSheen: isHero,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: barColor.withValues(alpha: 0.16),
                child: Icon(
                  item.isOverall
                      ? Icons.account_balance_wallet_outlined
                      : SpendingVisuals.iconForKey(item.categoryIcon),
                  size: 18,
                  color: barColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.localizedTitle(isKm: isKm),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: barColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${health.localizedLabel(isKm: isKm)} • $usedPct%',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: barColor,
                            ),
                          ),
                        ),
                        if (item.rollover &&
                            item.rolloverBonus.minorUnits > BigInt.zero)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isKm
                                  ? '+${item.rolloverBonus.formatBanking(locale: locale)} Rollover'
                                  : '+${item.rolloverBonus.formatBanking(locale: locale)} rollover',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white70 : Colors.black54,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: onEdit,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: theme.colorScheme.error,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Progress Bar (Green / Amber / Red)
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 10),

          // Spent vs Limit vs Remaining
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isKm ? 'បានចំណាយ' : 'Spent',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    Text(
                      item.spent.formatBanking(locale: locale),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      isKm ? 'ដែនកំណត់' : 'Limit',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    Text(
                      item.effectiveLimit.formatBanking(locale: locale),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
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
                      overAmount != null
                          ? (isKm ? 'លើស' : 'Over')
                          : (isKm ? 'នៅសល់' : 'Remaining'),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    Text(
                      overAmount != null
                          ? '-${overAmount.formatBanking(locale: locale)}'
                          : item.remaining.formatBanking(locale: locale),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: barColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Daily Allowance Banner
          if (dailyAllowance != null && overAmount == null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.today_outlined,
                    size: 15,
                    color: barColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isKm
                          ? 'អ្នកអាចចំណាយ ${dailyAllowance.formatBanking(locale: locale)}/ថ្ងៃ សម្រាប់ $daysLeft ថ្ងៃដែលនៅសល់ក្នុងខែនេះ'
                          : 'You can spend ${dailyAllowance.formatBanking(locale: locale)}/day for the remaining $daysLeft days',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Alert badges
          if (item.warningSent || item.exceededSent) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (item.warningSent)
                  _AlertPill(
                    label: isKm
                        ? 'បានផ្ញើការព្រមាន ${item.alertPercent}%'
                        : '${item.alertPercent}% warning sent',
                    color: const Color(0xFF38BDF8),
                  ),
                if (item.exceededSent)
                  _AlertPill(
                    label: isKm ? 'បានផ្ញើការជូនដំណឹងលើស 100%' : '100% alert sent',
                    color: const Color(0xFFEF4444),
                  ),
              ],
            ),
          ],

          // Over-budget culprit transactions highlight
          if (item.overBudgetTransactions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: Color(0xFFEF4444),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isKm
                              ? 'ប្រតិបត្តិការធំៗដែលបង្កឲ្យលើសថវិកា'
                              : 'Transactions causing overspend',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...item.overBudgetTransactions.map(
                    (tx) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${tx.displayTitle(isKm: isKm)} • ${DateFormat.MMMd(locale).format(tx.createdAt.toLocal())}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '-${tx.amount.formatBanking(locale: locale)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AlertPill extends StatelessWidget {
  const _AlertPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.notifications_active_outlined, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetEditorSheet extends StatefulWidget {
  const _BudgetEditorSheet({
    required this.month,
    required this.currency,
    required this.expenseCategories,
    required this.onSave,
    this.existing,
  });

  final DateTime month;
  final CurrencyCode currency;
  final List<SpendingCategory> expenseCategories;
  final BudgetStatusItem? existing;
  final Future<void> Function({
    required Money limit,
    String? categoryId,
    required int alertPercent,
    required bool rollover,
  }) onSave;

  @override
  State<_BudgetEditorSheet> createState() => _BudgetEditorSheetState();
}

class _BudgetEditorSheetState extends State<_BudgetEditorSheet> {
  late final TextEditingController _limitCtrl;
  String? _selectedCategoryId; // null = overall monthly budget
  late int _alertPercent;
  late bool _rollover;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _limitCtrl = TextEditingController(
      text: widget.existing?.limit.toDecimalString() ?? '',
    );
    _selectedCategoryId = widget.existing?.categoryId;
    _alertPercent = widget.existing?.alertPercent ?? 80;
    _rollover = widget.existing?.rollover ?? false;
  }

  @override
  void dispose() {
    _limitCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final limit = Money.tryParse(_limitCtrl.text.trim(), widget.currency);
    if (limit == null || limit.minorUnits <= BigInt.zero) {
      setState(() {
        _error = isKm
            ? 'សូមបញ្ចូលទឹកប្រាក់ថវិកាធំជាង 0។'
            : 'Please enter a budget limit greater than 0.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.onSave(
        limit: limit,
        categoryId: _selectedCategoryId,
        alertPercent: _alertPercent,
        rollover: _rollover,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on SpendingFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.localizedMessage(isKm: isKm);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: GlassContainer(
        borderRadius: 24,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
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
              widget.existing == null
                  ? (isKm ? 'កំណត់ថវិកាប្រចាំខែ' : 'Set Monthly Budget')
                  : (isKm ? 'កែប្រែថវិកា' : 'Edit Budget'),
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String?>(
                      initialValue: _selectedCategoryId,
                      isExpanded: true,
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            isKm
                                ? 'ថវិកាសរុបប្រចាំខែ (ទាំងអស់)'
                                : 'Overall Monthly Budget',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ...widget.expenseCategories.map(
                          (c) => DropdownMenuItem<String?>(
                            value: c.id,
                            child: Text(
                              c.localizedName(isKm: isKm),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: widget.existing != null
                          ? null
                          : (v) => setState(() => _selectedCategoryId = v),
                      decoration: InputDecoration(
                        labelText: isKm ? 'វិសាលភាពថវិកា' : 'Budget Scope',
                        prefixIcon: const Icon(Icons.category_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _limitCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: InputDecoration(
                        labelText: isKm
                            ? 'ដែនកំណត់ថវិកា (${widget.currency.code})'
                            : 'Monthly Limit (${widget.currency.code})',
                        suffixText: widget.currency.code,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isKm
                          ? 'ជូនដំណឹងការព្រមាននៅ៖ $_alertPercent%'
                          : 'Warning Alert Threshold: $_alertPercent%',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [60, 70, 80, 90].map((pct) {
                        return ChoiceChip(
                          label: Text('$pct%'),
                          selected: _alertPercent == pct,
                          onSelected: (_) =>
                              setState(() => _alertPercent = pct),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        isKm ? 'បន្តសមតុល្យនៅសល់ (Rollover)' : 'Enable Rollover',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        isKm
                            ? 'ទឹកប្រាក់ថវិកាដែលមិនបានចំណាយអស់ពីខែមុន នឹងបូកបន្ថែមចូលខែនេះ'
                            : 'Carry over unspent budget from previous month',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                      value: _rollover,
                      onChanged: (v) => setState(() => _rollover = v),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: theme.colorScheme.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(isKm ? 'រក្សាទុកថវិកា' : 'Save Budget'),
            ),
          ],
        ),
      ),
    );
  }
}

