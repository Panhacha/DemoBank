import 'package:demo_bank_app/core/utils/money.dart';

/// Data for a single week's income and expense in the monthly bar chart.
class WeeklyBarData {
  const WeeklyBarData({
    required this.weekNumber,
    required this.label,
    required this.incomeMinor,
    required this.expenseMinor,
  });

  final int weekNumber;
  final String label;
  final BigInt incomeMinor;
  final BigInt expenseMinor;

  double get incomeMajor => (incomeMinor / BigInt.from(100)).toDouble();
  double get expenseMajor => (expenseMinor / BigInt.from(100)).toDouble();
}

/// Monthly summary aggregating total income vs expense for the active month,
/// separated by USD and KHR currencies without fake conversion.
class MonthlySummary {
  const MonthlySummary({
    required this.year,
    required this.month,
    required this.incomeUsd,
    required this.expenseUsd,
    required this.incomeKhr,
    required this.expenseKhr,
    required this.weeklyBarsUsd,
    required this.weeklyBarsKhr,
  });

  factory MonthlySummary.empty({int? year, int? month}) {
    final now = DateTime.now();
    final y = year ?? now.year;
    final m = month ?? now.month;
    return MonthlySummary(
      year: y,
      month: m,
      incomeUsd: Money.fromMinorUnits(BigInt.zero, CurrencyCode.usd),
      expenseUsd: Money.fromMinorUnits(BigInt.zero, CurrencyCode.usd),
      incomeKhr: Money.fromMinorUnits(BigInt.zero, CurrencyCode.khr),
      expenseKhr: Money.fromMinorUnits(BigInt.zero, CurrencyCode.khr),
      weeklyBarsUsd: _generateEmptyWeeks(),
      weeklyBarsKhr: _generateEmptyWeeks(),
    );
  }

  static List<WeeklyBarData> _generateEmptyWeeks() {
    return List.generate(4, (index) {
      return WeeklyBarData(
        weekNumber: index + 1,
        label: 'W${index + 1}',
        incomeMinor: BigInt.zero,
        expenseMinor: BigInt.zero,
      );
    });
  }

  final int year;
  final int month;
  final Money incomeUsd;
  final Money expenseUsd;
  final Money incomeKhr;
  final Money expenseKhr;
  final List<WeeklyBarData> weeklyBarsUsd;
  final List<WeeklyBarData> weeklyBarsKhr;

  Money getNetUsd() => incomeUsd - expenseUsd;
  Money getNetKhr() => incomeKhr - expenseKhr;
}

