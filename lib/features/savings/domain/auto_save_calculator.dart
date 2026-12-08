import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';

/// Pure integer math utilities for Auto Save rules, Round-Up calculations,
/// and PIN confirmation threshold checks.
abstract final class AutoSaveCalculator {
  /// Sensitive action threshold requiring PIN confirmation:
  /// - USD: >= $100.00 (10,000 minor units)
  /// - KHR: >= 400,000 KHR (40,000,000 minor units)
  /// - Percent of income: >= 25.00% (2,500 bp)
  static final BigInt pinThresholdUsdMinor = BigInt.from(10000);
  static final BigInt pinThresholdKhrMinor = BigInt.from(40000000);
  static const int pinThresholdPercentBp = 2500;

  /// Computes exact integer round-up savings for a spending transaction.
  ///
  /// Examples:
  /// - Spend `$0.60` (60 minor) with step `$1.00` (100 minor) -> `$0.40` (40 minor).
  /// - Spend `$2.00` (200 minor) with step `$1.00` (100 minor) -> `$0.00` (0 minor).
  /// - Spend `2,300 KHR` (230,000 minor) with step `1,000 KHR` (100,000 minor) -> `700 KHR` (70,000 minor).
  static BigInt computeRoundUpMinor({
    required BigInt spendMinor,
    required BigInt stepMinor,
    BigInt? remainingDailyCapMinor,
  }) {
    if (spendMinor <= BigInt.zero || stepMinor <= BigInt.zero) {
      return BigInt.zero;
    }
    final rem = spendMinor % stepMinor;
    if (rem == BigInt.zero) return BigInt.zero;
    var saved = stepMinor - rem;
    if (remainingDailyCapMinor != null) {
      if (remainingDailyCapMinor <= BigInt.zero) return BigInt.zero;
      if (saved > remainingDailyCapMinor) {
        saved = remainingDailyCapMinor;
      }
    }
    return saved;
  }

  /// Computes `% of income` auto-save amount using integer round half up:
  /// `((incomeMinor * percentBp) + 5000) ~/ 10000`, clamped by [maxPerRunMinor].
  static BigInt computePercentOfIncomeMinor({
    required BigInt incomeMinor,
    required int percentBp,
    BigInt? maxPerRunMinor,
  }) {
    if (incomeMinor <= BigInt.zero || percentBp <= 0) return BigInt.zero;
    var computed =
        ((incomeMinor * BigInt.from(percentBp)) + BigInt.from(5000)) ~/
            BigInt.from(10000);
    if (maxPerRunMinor != null &&
        maxPerRunMinor > BigInt.zero &&
        computed > maxPerRunMinor) {
      computed = maxPerRunMinor;
    }
    return computed;
  }

  /// Evaluates whether saving or editing a rule exceeds the sensitive-action
  /// threshold and therefore requires PIN/biometric confirmation.
  static bool requiresPinForRule({
    required AutoSaveType type,
    required CurrencyCode currency,
    required BigInt amountMinor,
    required int percentBp,
    BigInt? maxPerRunMinor,
  }) {
    final threshold = currency == CurrencyCode.usd
        ? pinThresholdUsdMinor
        : pinThresholdKhrMinor;

    return switch (type) {
      AutoSaveType.fixed => amountMinor >= threshold,
      AutoSaveType.percentOfIncome =>
        percentBp >= pinThresholdPercentBp ||
            (maxPerRunMinor != null && maxPerRunMinor >= threshold),
      AutoSaveType.roundUp =>
        (maxPerRunMinor != null && maxPerRunMinor >= threshold) ||
            amountMinor >= threshold,
    };
  }
}

