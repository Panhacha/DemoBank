import 'package:demo_bank_app/core/utils/money.dart';

/// Pure integer-math DEMO savings interest calculator.
///
/// Mirrors the PostgreSQL `accrue_interest()` RPC formula exactly:
///   `daily_interest_minor = ((balance_minor * annual_rate_bp) + 1825000) ~/ 3650000`
///
/// Rounding rule: **Round Half Up** on positive minor units:
///   - Denominator: `365 * 10,000 = 3,650,000`
///   - Half-step: `3,650,000 ~/ 2 = 1,825,000`
///   - Never uses floating-point arithmetic.
abstract final class SavingsInterestCalculator {
  static final BigInt _denominator = BigInt.from(3650000);
  static final BigInt _halfUpOffset = BigInt.from(1825000);

  /// Computes a single day's accrued interest in minor units.
  /// Returns 0 if `balanceMinor <= 0`, `annualRateBp <= 0`, or
  /// `balanceMinor < minBalanceMinor`.
  static BigInt computeDailyInterestMinor({
    required BigInt balanceMinor,
    required int annualRateBp,
    BigInt? minBalanceMinor,
  }) {
    if (balanceMinor <= BigInt.zero || annualRateBp <= 0) {
      return BigInt.zero;
    }
    if (minBalanceMinor != null && balanceMinor < minBalanceMinor) {
      return BigInt.zero;
    }
    final numerator = balanceMinor * BigInt.from(annualRateBp);
    return (numerator + _halfUpOffset) ~/ _denominator;
  }

  /// Estimates monthly (30-day) interest using exact integer daily accrual.
  static Money estimateMonthlyInterest({
    required Money balance,
    required int annualRateBp,
    Money? minBalance,
    int days = 30,
  }) {
    final daily = computeDailyInterestMinor(
      balanceMinor: balance.minorUnits,
      annualRateBp: annualRateBp,
      minBalanceMinor: minBalance?.minorUnits,
    );
    return Money.fromMinorUnits(daily * BigInt.from(days), balance.currency);
  }
}

