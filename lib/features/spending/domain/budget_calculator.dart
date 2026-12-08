import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/spending/domain/budget_models.dart';

/// Pure integer/date math utilities for monthly budgeting progress,
/// alert thresholds, and daily spending allowance.
abstract final class BudgetCalculator {
  /// Determines green / amber / red health status using exact integer math.
  static BudgetHealthLevel healthLevel({
    required BigInt spentMinor,
    required BigInt effectiveLimitMinor,
    int alertPercent = 80,
  }) {
    if (effectiveLimitMinor <= BigInt.zero) {
      return spentMinor > BigInt.zero
          ? BudgetHealthLevel.exceeded
          : BudgetHealthLevel.healthy;
    }
    if (spentMinor >= effectiveLimitMinor) {
      return BudgetHealthLevel.exceeded;
    }
    if (spentMinor * BigInt.from(100) >=
        effectiveLimitMinor * BigInt.from(alertPercent)) {
      return BudgetHealthLevel.warning;
    }
    return BudgetHealthLevel.healthy;
  }

  /// Integer percentage used (round half up, uncapped so >100% is visible).
  static int usedPercent({
    required BigInt spentMinor,
    required BigInt effectiveLimitMinor,
  }) {
    if (effectiveLimitMinor <= BigInt.zero || spentMinor <= BigInt.zero) {
      return 0;
    }
    return (((spentMinor * BigInt.from(100)) + (effectiveLimitMinor ~/ BigInt.two)) ~/
            effectiveLimitMinor)
        .toInt();
  }

  /// Clamped 0.0..1.0 ratio for progress bars.
  static double progressRatio({
    required BigInt spentMinor,
    required BigInt effectiveLimitMinor,
  }) {
    if (effectiveLimitMinor <= BigInt.zero || spentMinor <= BigInt.zero) {
      return 0.0;
    }
    if (spentMinor >= effectiveLimitMinor) return 1.0;
    return (spentMinor.toDouble() / effectiveLimitMinor.toDouble())
        .clamp(0.0, 1.0);
  }

  /// Number of days remaining in [month] (inclusive of today for current month).
  /// Returns total days in month for future months, and 0 for past months.
  static int remainingDaysInMonth({
    required DateTime month,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final monthStart = DateTime(month.year, month.month, 1);
    final nextMonthStart = DateTime(month.year, month.month + 1, 1);
    final daysInMonth = nextMonthStart.difference(monthStart).inDays;

    if (today.isBefore(monthStart)) {
      return daysInMonth;
    }
    if (!today.isBefore(nextMonthStart)) {
      return 0;
    }
    return nextMonthStart.difference(today).inDays;
  }

  /// Exact integer daily allowance ("you can spend X/day for the rest of the month").
  /// Uses floor division so the user never accidentally exceeds budget by rounding up.
  /// Returns `null` for completed past months; returns 0 when over budget.
  static Money? computeDailyAllowance({
    required Money remaining,
    required DateTime month,
    DateTime? now,
  }) {
    final daysLeft = remainingDaysInMonth(month: month, now: now);
    if (daysLeft <= 0) return null;
    if (remaining.minorUnits <= BigInt.zero) {
      return Money.fromMinorUnits(BigInt.zero, remaining.currency);
    }
    final perDayMinor = remaining.minorUnits ~/ BigInt.from(daysLeft);
    return Money.fromMinorUnits(perDayMinor, remaining.currency);
  }
}

