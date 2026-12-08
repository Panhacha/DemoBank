import 'dart:io';

import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

enum AnalyticsPeriod {
  thisMonth,
  last3Months,
  allTime,
}

class AnalyticsData {
  const AnalyticsData({
    required this.currency,
    required this.period,
    required this.year,
    required this.totalSpent,
    required this.totalReceived,
    required this.netChange,
    required this.dailySpending,
    required this.weeklySeries,
    required this.categories,
    required this.transactions,
    required this.allTransactions,
    this.activeAccountId,
    this.periodTotalIncome,
    this.periodTotalSpent,
    this.expenseChangePercentVsPrev,
    this.monthlyBudget,
    this.selectedWeek,
    this.selectedCategoryId,
  });

  final String? activeAccountId;
  final Money? periodTotalIncome;
  final Money? periodTotalSpent;
  final CurrencyCode currency;
  final AnalyticsPeriod period;
  final int year;
  final Money totalSpent;
  final Money totalReceived;
  final Money netChange;
  final Map<DateTime, Money> dailySpending;
  final List<WeeklySeriesPoint> weeklySeries;
  final List<AnalyticsCategoryBreakdown> categories;
  final List<BankTransaction> transactions;
  final List<BankTransaction> allTransactions;
  final double? expenseChangePercentVsPrev;
  final MonthlyBudgetSnapshot? monthlyBudget;
  final String? selectedWeek;
  final String? selectedCategoryId;

  AnalyticsStateModel toSchemaState({
    String locale = 'km',
    ExportJobState? exportJob,
  }) {
    final suiteCurrency = SuiteCurrencyCode.fromMoneyCurrency(currency);
    final mappedPeriod = switch (period) {
      AnalyticsPeriod.thisMonth => SuiteAnalyticsPeriod.thisMonth,
      AnalyticsPeriod.last3Months => SuiteAnalyticsPeriod.last3Months,
      AnalyticsPeriod.allTime => SuiteAnalyticsPeriod.allTime,
    };
    final pIncome = periodTotalIncome ?? totalReceived;
    final pSpent = periodTotalSpent ?? totalSpent;
    final pNet = Money.fromMinorUnits(
      pIncome.minorUnits - pSpent.minorUnits,
      currency,
    );
    return AnalyticsStateModel(
      status: SuiteAnalyticsStatus.success,
      filters: AnalyticsFiltersModel(
        period: mappedPeriod,
        currency: suiteCurrency,
        year: year,
        selectedWeek: selectedWeek,
        selectedCategoryId: selectedCategoryId,
      ),
      summary: AnalyticsSummaryModel(
        totalExpense: SuiteMoneyAmount.fromMoney(totalSpent, locale: locale),
        totalIncome: SuiteMoneyAmount.fromMoney(totalReceived, locale: locale),
        netFlow: SuiteMoneyAmount.fromMoney(netChange, locale: locale),
        expenseChangePercentVsPrev: expenseChangePercentVsPrev,
        monthlyBudget: monthlyBudget,
      ),
      monthlyBreakdown: MonthlyBreakdownModel(
        currency: suiteCurrency,
        year: year,
        periodIncome: SuiteMoneyAmount.fromMoney(pIncome, locale: locale),
        periodExpense: SuiteMoneyAmount.fromMoney(pSpent, locale: locale),
        periodNetFlow: SuiteMoneyAmount.fromMoney(pNet, locale: locale),
        weeklySeries: weeklySeries,
      ),
      categories: categories,
      transactions: [
        for (final tx in transactions)
          AnalyticsTransactionItem(
            id: tx.id,
            referenceId: tx.reference ?? tx.id,
            title: tx.effectiveCounterparty,
            subtitle: tx.note,
            type: tx.isIncomingFor(activeAccountId)
                ? SuiteTxFlowType.income
                : SuiteTxFlowType.expense,
            categoryId: classifyAnalyticsCategory(tx).id,
            amount: SuiteMoneyAmount.fromMoney(tx.amount, locale: locale),
            occurredAt: tx.createdAt,
            weekLabel: weekLabelForDate(tx.createdAt),
            status: switch (tx.status) {
              TransactionStatus.success => SuiteTxStatus.completed,
              TransactionStatus.pending => SuiteTxStatus.pending,
              TransactionStatus.failed => SuiteTxStatus.failed,
            },
          ),
      ],
      exportJob: exportJob,
    );
  }
}

class AnalyticsCategoryMeta {
  const AnalyticsCategoryMeta({
    required this.id,
    required this.nameKh,
    required this.nameEn,
    required this.iconKey,
    required this.colorHex,
  });

  final String id;
  final String nameKh;
  final String nameEn;
  final String iconKey;
  final String colorHex;
}

const kAnalyticsCategoryMetas = <String, AnalyticsCategoryMeta>{
  'transfer': AnalyticsCategoryMeta(
    id: 'transfer',
    nameKh: 'ផ្ទេរប្រាក់',
    nameEn: 'Transfers',
    iconKey: 'swap_horiz',
    colorHex: '#E5E5E7',
  ),
  'khqr': AnalyticsCategoryMeta(
    id: 'khqr',
    nameKh: 'ស្កេន KHQR',
    nameEn: 'KHQR Payments',
    iconKey: 'qr_code',
    colorHex: '#E5484D',
  ),
  'bills': AnalyticsCategoryMeta(
    id: 'bills',
    nameKh: 'វិក្កយបត្រ & ទឹកភ្លើង',
    nameEn: 'Bills & Utilities',
    iconKey: 'receipt_long',
    colorHex: '#D43B40',
  ),
  'topup': AnalyticsCategoryMeta(
    id: 'topup',
    nameKh: 'បញ្ចូលកាតទូរស័ព្ទ',
    nameEn: 'Mobile Top-Up',
    iconKey: 'phone_android',
    colorHex: '#A1A1A6',
  ),
  'other': AnalyticsCategoryMeta(
    id: 'other',
    nameKh: 'ផ្សេងៗ',
    nameEn: 'Other Expenses',
    iconKey: 'category',
    colorHex: '#71717A',
  ),
};

AnalyticsCategoryMeta classifyAnalyticsCategory(BankTransaction tx) {
  final noteLower = (tx.note ?? '').toLowerCase();
  final cpLower = tx.effectiveCounterparty.toLowerCase();
  if (tx.type == TransactionType.qrPayment || noteLower.contains('khqr')) {
    return kAnalyticsCategoryMetas['khqr']!;
  }
  if (cpLower.contains('smart') ||
      cpLower.contains('cellcard') ||
      cpLower.contains('metfone') ||
      noteLower.contains('top_up') ||
      noteLower.contains('top-up')) {
    return kAnalyticsCategoryMetas['topup']!;
  }
  if (tx.type == TransactionType.payment ||
      cpLower.contains('edc') ||
      cpLower.contains('ppwsa') ||
      cpLower.contains('ezecom') ||
      cpLower.contains('sinet') ||
      noteLower.contains('bill')) {
    return kAnalyticsCategoryMetas['bills']!;
  }
  if (tx.type == TransactionType.transfer ||
      tx.type == TransactionType.transferOut ||
      tx.type == TransactionType.transferIn) {
    return kAnalyticsCategoryMetas['transfer']!;
  }
  return kAnalyticsCategoryMetas['other']!;
}

String weekLabelForDate(DateTime date) {
  final day = date.toLocal().day;
  final weekIndex = ((day - 1) ~/ 7) + 1;
  return 'W${weekIndex.clamp(1, 5)}';
}

final analyticsPeriodProvider =
    NotifierProvider<AnalyticsPeriodNotifier, AnalyticsPeriod>(
  AnalyticsPeriodNotifier.new,
);

class AnalyticsPeriodNotifier extends Notifier<AnalyticsPeriod> {
  @override
  AnalyticsPeriod build() => AnalyticsPeriod.thisMonth;

  void select(AnalyticsPeriod period) => state = period;
}

final analyticsYearProvider = NotifierProvider<AnalyticsYearNotifier, int>(
  AnalyticsYearNotifier.new,
);

class AnalyticsYearNotifier extends Notifier<int> {
  @override
  int build() => DateTime.now().year;

  void select(int year) => state = year.clamp(2000, 2100);
}

final analyticsSelectedWeekProvider =
    NotifierProvider<AnalyticsSelectedWeekNotifier, String?>(
  AnalyticsSelectedWeekNotifier.new,
);

class AnalyticsSelectedWeekNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void toggle(String? weekLabel) {
    state = (state == weekLabel) ? null : weekLabel;
  }

  void clear() => state = null;
}

final analyticsSelectedCategoryProvider =
    NotifierProvider<AnalyticsSelectedCategoryNotifier, String?>(
  AnalyticsSelectedCategoryNotifier.new,
);

class AnalyticsSelectedCategoryNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void toggle(String? categoryId) {
    state = (state == categoryId) ? null : categoryId;
  }

  void clear() => state = null;
}

class AnalyticsBudgetNotifier extends AsyncNotifier<Map<CurrencyCode, BigInt>> {
  static const _usdKey = 'analytics_budget_usd_minor';
  static const _khrKey = 'analytics_budget_khr_minor';

  @override
  Future<Map<CurrencyCode, BigInt>> build() async {
    try {
      final storage = ref.read(secureStorageProvider);
      final usdRaw = await storage.read(_usdKey);
      final khrRaw = await storage.read(_khrKey);
      return {
        CurrencyCode.usd:
            BigInt.tryParse(usdRaw ?? '') ?? BigInt.from(50000), // $500.00
        CurrencyCode.khr:
            BigInt.tryParse(khrRaw ?? '') ?? BigInt.from(200000000), // 2,000,000 KHR
      };
    } catch (_) {
      return {
        CurrencyCode.usd: BigInt.from(50000),
        CurrencyCode.khr: BigInt.from(200000000),
      };
    }
  }

  Future<void> setLimit(CurrencyCode currency, Money limit) async {
    final current = Map<CurrencyCode, BigInt>.from(state.asData?.value ?? {});
    current[currency] = limit.minorUnits;
    state = AsyncData(current);
    try {
      await ref.read(secureStorageProvider).write(
            currency == CurrencyCode.usd ? _usdKey : _khrKey,
            limit.minorUnits.toString(),
          );
    } catch (_) {}
  }
}

final analyticsBudgetLimitProvider =
    AsyncNotifierProvider<AnalyticsBudgetNotifier, Map<CurrencyCode, BigInt>>(
  AnalyticsBudgetNotifier.new,
);

class AnalyticsExportNotifier extends Notifier<ExportJobState?> {
  @override
  ExportJobState? build() => null;

  Future<ExportJobState> exportReport({
    required AnalyticsData data,
    required SuiteExportFormat format,
    required String localeCode,
  }) async {
    state = ExportJobState(
      format: format,
      status: SuiteExportJobStatus.generating,
    );
    try {
      final dir = await getTemporaryDirectory();
      final ts = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final ext = format == SuiteExportFormat.csv ? 'csv' : 'pdf';
      final file = File('${dir.path}/demo_bank_analytics_$ts.$ext');

      if (format == SuiteExportFormat.csv) {
        final buf = StringBuffer()
          ..writeln('ID,Reference,Date,Week,Type,Category,Counterparty,Currency,Amount,Status,Note');
        for (final tx in data.transactions) {
          final flow = tx.isIncomingFor(data.activeAccountId) ? 'INCOME' : 'EXPENSE';
          final cat = classifyAnalyticsCategory(tx).nameEn;
          final cp = tx.effectiveCounterparty.replaceAll('"', '""');
          final note = (tx.note ?? '').replaceAll('"', '""');
          buf.writeln(
            '"${tx.id}","${tx.reference ?? tx.id}","${tx.createdAt.toIso8601String()}","${weekLabelForDate(tx.createdAt)}","$flow","$cat","$cp","${tx.currency.code}","${tx.amount.toDecimalString()}","${tx.status.name}","$note"',
          );
        }
        await file.writeAsString(buf.toString());
      } else {
        final doc = pw.Document();
        doc.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            build: (context) => [
              pw.Header(
                level: 0,
                child: pw.Text(
                  'Demo Bank Analytics Statement (${data.currency.code} - ${data.year})',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Text(
                'Total Income: ${data.totalReceived.format(locale: "en")}   |   Total Expense: ${data.totalSpent.format(locale: "en")}   |   Net Flow: ${data.netChange.format(locale: "en")}',
              ),
              pw.SizedBox(height: 16),
              pw.TableHelper.fromTextArray(
                headers: ['Date', 'Type', 'Counterparty', 'Amount', 'Week'],
                data: [
                  for (final tx in data.transactions)
                    [
                      DateFormat('yyyy-MM-dd HH:mm').format(tx.createdAt.toLocal()),
                      tx.isIncomingFor(data.activeAccountId) ? 'INCOME' : 'EXPENSE',
                      tx.effectiveCounterparty,
                      tx.amount.format(locale: 'en'),
                      weekLabelForDate(tx.createdAt),
                    ],
                ],
              ),
            ],
          ),
        );
        await file.writeAsBytes(await doc.save());
      }

      final uri = file.uri.toString();
      final ready = ExportJobState(
        format: format,
        status: SuiteExportJobStatus.ready,
        downloadUrl: uri,
      );
      state = ready;

      if (!kIsWeb) {
        try {
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(file.path)],
              text: localeCode == 'km'
                  ? 'របាយការណ៍ចំណាយ និងវិភាគ (${data.currency.code})'
                  : 'Spending Analytics Report (${data.currency.code})',
            ),
          );
        } catch (_) {}
      }
      return ready;
    } catch (_) {
      final failed = ExportJobState(
        format: format,
        status: SuiteExportJobStatus.failed,
      );
      state = failed;
      return failed;
    }
  }
}

final analyticsExportJobProvider =
    NotifierProvider<AnalyticsExportNotifier, ExportJobState?>(
  AnalyticsExportNotifier.new,
);

double _toMajorDouble(BigInt minor, CurrencyCode currency) {
  return double.tryParse(Money.fromMinorUnits(minor, currency).toDecimalString()) ?? 0.0;
}

final analyticsDataProvider = FutureProvider<AnalyticsData>((ref) async {
  final period = ref.watch(analyticsPeriodProvider);
  final selectedYear = ref.watch(analyticsYearProvider);
  final selectedWeek = ref.watch(analyticsSelectedWeekProvider);
  final selectedCategoryId = ref.watch(analyticsSelectedCategoryProvider);
  final selectedAccount = ref.watch(selectedAccountProvider);
  final budgetsMap = ref.watch(analyticsBudgetLimitProvider).asData?.value ?? const {};
  final repo = ref.watch(transactionRepositoryProvider);

  final sub = repo.watchTransactionChanges().listen((_) {
    ref.invalidateSelf();
  });
  ref.onDispose(sub.cancel);

  final currency = selectedAccount?.currency ?? CurrencyCode.usd;
  final now = DateTime.now();

  DateTime? start;
  DateTime? end;
  DateTime? prevStart;
  DateTime? prevEnd;

  switch (period) {
    case AnalyticsPeriod.thisMonth:
      final targetMonth = selectedYear == now.year ? now.month : 12;
      start = DateTime(selectedYear, targetMonth, 1);
      end = DateTime(selectedYear, targetMonth + 1, 1);
      prevStart = DateTime(selectedYear, targetMonth - 1, 1);
      prevEnd = start;
      break;
    case AnalyticsPeriod.last3Months:
      final targetMonth = selectedYear == now.year ? now.month : 12;
      start = DateTime(selectedYear, targetMonth - 2, 1);
      end = DateTime(selectedYear, targetMonth + 1, 1);
      prevStart = DateTime(selectedYear, targetMonth - 5, 1);
      prevEnd = start;
      break;
    case AnalyticsPeriod.allTime:
      start = null;
      end = null;
      break;
  }

  final rawTransactions = await repo.fetchTransactions(
    filter: TransactionFilter(
      accountId: selectedAccount?.id,
      currency: currency,
      customStartDate: start,
    ),
    limit: 200,
    offset: 0,
  );

  // Respect year/end filter when user inspects a non-current year or period
  final periodTransactions = rawTransactions.where((tx) {
    final local = tx.createdAt.toLocal();
    if (period == AnalyticsPeriod.allTime) {
      return selectedYear == now.year || local.year == selectedYear;
    }
    if (start != null && local.isBefore(start)) return false;
    if (end != null && !local.isBefore(end)) return false;
    return true;
  }).toList();

  // Compute previous period spending delta when applicable
  double? expenseChangePercent;
  if (prevStart != null && prevEnd != null) {
    try {
      final prevList = await repo.fetchTransactions(
        filter: TransactionFilter(
          accountId: selectedAccount?.id,
          currency: currency,
          customStartDate: prevStart,
        ),
        limit: 200,
        offset: 0,
      );
      var prevSpent = BigInt.zero;
      for (final tx in prevList) {
        final local = tx.createdAt.toLocal();
        if (!local.isBefore(prevStart) &&
            local.isBefore(prevEnd) &&
            !tx.isIncomingFor(selectedAccount?.id)) {
          prevSpent += tx.amount.minorUnits;
        }
      }
      var curSpent = BigInt.zero;
      for (final tx in periodTransactions) {
        if (!tx.isIncomingFor(selectedAccount?.id)) {
          curSpent += tx.amount.minorUnits;
        }
      }
      if (prevSpent > BigInt.zero) {
        expenseChangePercent =
            ((curSpent - prevSpent).toDouble() / prevSpent.toDouble()) * 100.0;
      }
    } catch (_) {}
  }

  // Weekly series W1..W5 (bounded to selected month or anchor month)
  final anchorMonth = (selectedYear == now.year) ? now.month : 12;
  final daysInMonth = DateTime(selectedYear, anchorMonth + 1, 0).day;
  final weekIncomeMinor = <String, BigInt>{
    'W1': BigInt.zero,
    'W2': BigInt.zero,
    'W3': BigInt.zero,
    'W4': BigInt.zero,
    'W5': BigInt.zero,
  };
  final weekExpenseMinor = <String, BigInt>{
    'W1': BigInt.zero,
    'W2': BigInt.zero,
    'W3': BigInt.zero,
    'W4': BigInt.zero,
    'W5': BigInt.zero,
  };

  BigInt totalPeriodSpent = BigInt.zero;
  BigInt totalPeriodReceived = BigInt.zero;
  final categoryTotals = <String, BigInt>{};
  final categoryCounts = <String, int>{};

  for (final tx in periodTransactions) {
    final isIncoming = tx.isIncomingFor(selectedAccount?.id);
    final wLabel = weekLabelForDate(tx.createdAt);

    if (isIncoming) {
      totalPeriodReceived += tx.amount.minorUnits;
      weekIncomeMinor[wLabel] =
          (weekIncomeMinor[wLabel] ?? BigInt.zero) + tx.amount.minorUnits;
    } else {
      totalPeriodSpent += tx.amount.minorUnits;
      weekExpenseMinor[wLabel] =
          (weekExpenseMinor[wLabel] ?? BigInt.zero) + tx.amount.minorUnits;

      final cat = classifyAnalyticsCategory(tx);
      categoryTotals[cat.id] =
          (categoryTotals[cat.id] ?? BigInt.zero) + tx.amount.minorUnits;
      categoryCounts[cat.id] = (categoryCounts[cat.id] ?? 0) + 1;
    }
  }

  // Build weekly series points with ISO dates
  final dfIso = DateFormat('yyyy-MM-dd');
  final weeklySeries = <WeeklySeriesPoint>[];
  for (var w = 1; w <= 5; w++) {
    final label = 'W$w';
    final sDay = ((w - 1) * 7) + 1;
    final eDay = (w * 7) > daysInMonth ? daysInMonth : (w * 7);
    final sDate = sDay <= daysInMonth ? DateTime(selectedYear, anchorMonth, sDay) : null;
    final eDate = sDay <= daysInMonth ? DateTime(selectedYear, anchorMonth, eDay) : null;
    final inc = _toMajorDouble(weekIncomeMinor[label]!, currency);
    final exp = _toMajorDouble(weekExpenseMinor[label]!, currency);
    weeklySeries.add(
      WeeklySeriesPoint(
        weekLabel: label,
        startDate: sDate != null ? dfIso.format(sDate) : null,
        endDate: eDate != null ? dfIso.format(eDate) : null,
        income: inc,
        expense: exp,
        netFlow: inc - exp,
      ),
    );
  }

  // Build category breakdown sorted descending
  final categories = <AnalyticsCategoryBreakdown>[];
  for (final entry in categoryTotals.entries) {
    final meta = kAnalyticsCategoryMetas[entry.key] ?? kAnalyticsCategoryMetas['other']!;
    final pct = totalPeriodSpent > BigInt.zero
        ? (entry.value.toDouble() / totalPeriodSpent.toDouble()) * 100.0
        : 0.0;
    categories.add(
      AnalyticsCategoryBreakdown(
        id: meta.id,
        nameKh: meta.nameKh,
        nameEn: meta.nameEn,
        iconKey: meta.iconKey,
        colorHex: meta.colorHex,
        amount: SuiteMoneyAmount.fromMoney(
          Money.fromMinorUnits(entry.value, currency),
        ),
        percentage: pct.clamp(0.0, 100.0),
        transactionCount: categoryCounts[entry.key] ?? 0,
      ),
    );
  }
  categories.sort((a, b) => b.amount.amount.compareTo(a.amount.amount));

  // Filter transactions by selectedWeek & selectedCategoryId
  final filteredTransactions = periodTransactions.where((tx) {
    if (selectedWeek != null && weekLabelForDate(tx.createdAt) != selectedWeek) {
      return false;
    }
    if (selectedCategoryId != null &&
        classifyAnalyticsCategory(tx).id != selectedCategoryId) {
      return false;
    }
    return true;
  }).toList();

  // Compute displayed KPIs for active filters (matching selected week/category if active)
  BigInt spentMinor = BigInt.zero;
  BigInt receivedMinor = BigInt.zero;
  final dailySpending = <DateTime, BigInt>{};

  for (final tx in filteredTransactions) {
    final isIncoming = tx.isIncomingFor(selectedAccount?.id);
    final txDate = DateTime(
      tx.createdAt.year,
      tx.createdAt.month,
      tx.createdAt.day,
    );
    if (isIncoming) {
      receivedMinor += tx.amount.minorUnits;
    } else {
      spentMinor += tx.amount.minorUnits;
      dailySpending[txDate] =
          (dailySpending[txDate] ?? BigInt.zero) + tx.amount.minorUnits;
    }
  }

  final budgetLimitMinor = budgetsMap[currency] ??
      (currency == CurrencyCode.usd ? BigInt.from(50000) : BigInt.from(200000000));
  final remainingPct = budgetLimitMinor > BigInt.zero
      ? (((budgetLimitMinor - totalPeriodSpent).toDouble() /
                  budgetLimitMinor.toDouble()) *
              100.0)
          .clamp(0.0, 100.0)
      : 0.0;

  final monthlyBudget = MonthlyBudgetSnapshot(
    limit: SuiteMoneyAmount.fromMoney(
      Money.fromMinorUnits(budgetLimitMinor, currency),
    ),
    spent: SuiteMoneyAmount.fromMoney(
      Money.fromMinorUnits(totalPeriodSpent, currency),
    ),
    remainingPercent: remainingPct,
  );

  return AnalyticsData(
    activeAccountId: selectedAccount?.id,
    periodTotalIncome: Money.fromMinorUnits(totalPeriodReceived, currency),
    periodTotalSpent: Money.fromMinorUnits(totalPeriodSpent, currency),
    currency: currency,
    period: period,
    year: selectedYear,
    totalSpent: Money.fromMinorUnits(spentMinor, currency),
    totalReceived: Money.fromMinorUnits(receivedMinor, currency),
    netChange: Money.fromMinorUnits(receivedMinor - spentMinor, currency),
    dailySpending: dailySpending.map(
      (k, v) => MapEntry(k, Money.fromMinorUnits(v, currency)),
    ),
    weeklySeries: weeklySeries,
    categories: categories,
    transactions: filteredTransactions,
    allTransactions: periodTransactions,
    expenseChangePercentVsPrev: expenseChangePercent,
    monthlyBudget: monthlyBudget,
    selectedWeek: selectedWeek,
    selectedCategoryId: selectedCategoryId,
  );
});
