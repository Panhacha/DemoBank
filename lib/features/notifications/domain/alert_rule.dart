import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/notifications/domain/transaction_alert_rules.dart';

enum AlertRuleType {
  lowBalance('low_balance'),
  largeTransaction('large_transaction'),
  billDue('bill_due');

  const AlertRuleType(this.value);
  final String value;

  static AlertRuleType fromString(String? raw) {
    switch (raw?.toLowerCase().trim()) {
      case 'large_transaction':
        return AlertRuleType.largeTransaction;
      case 'bill_due':
        return AlertRuleType.billDue;
      case 'low_balance':
      default:
        return AlertRuleType.lowBalance;
    }
  }
}

class AlertRule {
  const AlertRule({
    required this.id,
    required this.type,
    this.accountId,
    required this.thresholdMinor,
    required this.currency,
    this.daysBefore,
    required this.isActive,
    required this.hysteresisMinor,
    required this.isTriggered,
    this.lastTriggeredAt,
    required this.updatedAt,
  });

  final String id;
  final AlertRuleType type;
  final String? accountId;
  final BigInt thresholdMinor;
  final CurrencyCode currency;
  final int? daysBefore;
  final bool isActive;
  final BigInt hysteresisMinor;
  final bool isTriggered;
  final DateTime? lastTriggeredAt;
  final DateTime updatedAt;

  Money get thresholdMoney => Money.fromMinorUnits(thresholdMinor, currency);

  BigInt get effectiveHysteresisMinor => hysteresisMinor > BigInt.zero
      ? hysteresisMinor
      : LowBalanceEvaluator.defaultHysteresisMinor(thresholdMinor, currency);

  BigInt get rearmBalanceMinor => thresholdMinor + effectiveHysteresisMinor;

  factory AlertRule.fromJson(Map<String, dynamic> json) {
    final curr = CurrencyCode.fromCode(json['currency']?.toString() ?? 'USD');
    return AlertRule(
      id: json['id']?.toString() ?? '',
      type: AlertRuleType.fromString(json['type']?.toString()),
      accountId: json['account_id']?.toString(),
      thresholdMinor: BigInt.tryParse(json['threshold_minor']?.toString() ?? '0') ??
          BigInt.zero,
      currency: curr,
      daysBefore: json['days_before'] is int
          ? json['days_before'] as int
          : int.tryParse(json['days_before']?.toString() ?? ''),
      isActive: json['is_active'] == true,
      hysteresisMinor:
          BigInt.tryParse(json['hysteresis_minor']?.toString() ?? '0') ??
              BigInt.zero,
      isTriggered: json['is_triggered'] == true,
      lastTriggeredAt: json['last_triggered_at'] != null
          ? DateTime.tryParse(json['last_triggered_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? (DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class LowBalanceTransition {
  const LowBalanceTransition({
    required this.shouldFire,
    required this.nextTriggered,
    required this.rearmed,
  });

  final bool shouldFire;
  final bool nextTriggered;
  final bool rearmed;
}

/// Pure integer math evaluator & presets for Low Balance & Large Transaction alerts.
abstract final class LowBalanceEvaluator {
  /// Suggested default Low Balance thresholds: $10.00 USD / 40,000 KHR.
  static BigInt defaultLowBalanceThreshold(CurrencyCode currency) {
    return switch (currency) {
      CurrencyCode.khr => BigInt.from(4000000), // 40,000 KHR (minor = x100)
      CurrencyCode.jpy => BigInt.from(1500), // ¥1,500
      _ => BigInt.from(1000), // $10.00 / 10 EUR / 10 GBP / 350 THB
    };
  }

  /// Suggested default Large Transaction thresholds: $200.00 USD / 800,000 KHR.
  static BigInt defaultLargeTxThreshold(CurrencyCode currency) {
    return switch (currency) {
      CurrencyCode.khr => BigInt.from(80000000), // 800,000 KHR
      CurrencyCode.jpy => BigInt.from(30000), // ¥30,000
      _ => BigInt.from(20000), // $200.00
    };
  }

  /// Hysteresis buffer matching SQL `_default_low_balance_hysteresis`:
  /// max($1.00, 10%) for USD and max(4,000 KHR, 10%) for KHR.
  static BigInt defaultHysteresisMinor(
    BigInt thresholdMinor,
    CurrencyCode currency,
  ) {
    final tenPct = thresholdMinor ~/ BigInt.from(10);
    final minBuffer = switch (currency) {
      CurrencyCode.khr => BigInt.from(400000), // 4,000 KHR
      CurrencyCode.jpy => BigInt.from(150),
      _ => BigInt.from(100), // $1.00
    };
    return tenPct > minBuffer ? tenPct : minBuffer;
  }

  /// Evaluates hysteresis state transition on a balance update.
  ///
  /// - Fires ONCE when balance crosses below [thresholdMinor] while armed.
  /// - Does NOT fire on subsequent transactions while balance remains low.
  /// - Re-arms ONLY once balance rises >= [thresholdMinor] + [hysteresisMinor].
  static LowBalanceTransition evaluateCrossing({
    required BigInt balanceMinor,
    required BigInt thresholdMinor,
    required BigInt hysteresisMinor,
    required bool currentlyTriggered,
  }) {
    if (!currentlyTriggered && balanceMinor < thresholdMinor) {
      return const LowBalanceTransition(
        shouldFire: true,
        nextTriggered: true,
        rearmed: false,
      );
    }
    if (currentlyTriggered && balanceMinor >= (thresholdMinor + hysteresisMinor)) {
      return const LowBalanceTransition(
        shouldFire: false,
        nextTriggered: false,
        rearmed: true,
      );
    }
    return LowBalanceTransition(
      shouldFire: false,
      nextTriggered: currentlyTriggered,
      rearmed: false,
    );
  }

  static List<BigInt> lowBalancePresets(CurrencyCode currency) {
    return switch (currency) {
      CurrencyCode.khr => [
          BigInt.from(4000000), // 40,000 KHR
          BigInt.from(10000000), // 100,000 KHR
          BigInt.from(20000000), // 200,000 KHR
          BigInt.from(40000000), // 400,000 KHR
          BigInt.from(100000000), // 1,000,000 KHR
        ],
      _ => [
          BigInt.from(1000), // $10 / 10 EUR / etc.
          BigInt.from(2500), // $25
          BigInt.from(5000), // $50
          BigInt.from(10000), // $100
          BigInt.from(25000), // $250
        ],
    };
  }

  static List<BigInt> largeTxPresets(CurrencyCode currency) {
    return switch (currency) {
      CurrencyCode.khr => [
          BigInt.from(40000000), // 400,000 KHR
          BigInt.from(80000000), // 800,000 KHR
          BigInt.from(200000000), // 2,000,000 KHR
          BigInt.from(400000000), // 4,000,000 KHR
        ],
      _ => [
          BigInt.from(10000), // $100
          BigInt.from(20000), // $200
          BigInt.from(50000), // $500
          BigInt.from(100000), // $1,000
        ],
    };
  }

  static String previewLowBalanceText({
    required String accountLast4,
    required BigInt thresholdMinor,
    required CurrencyCode currency,
    required bool isKm,
  }) {
    final formatted =
        TransactionAlertRules.formatMinorAmount(thresholdMinor, currency.code);
    return isKm
        ? 'គណនីបញ្ចប់ដោយ $accountLast4 មានសមតុល្យទាបជាង $formatted។ ចុចដើម្បីបញ្ចូលប្រាក់។'
        : 'Account ending $accountLast4 dropped below $formatted. Tap to top up or transfer.';
  }

  static String previewLargeTxText({
    required BigInt thresholdMinor,
    required CurrencyCode currency,
    required bool isKm,
  }) {
    final formatted =
        TransactionAlertRules.formatMinorAmount(thresholdMinor, currency.code);
    return isKm
        ? 'ជូនដំណឹងភ្លាមៗរាល់ប្រតិបត្តិការចេញចាប់ពី $formatted ឡើងទៅ។'
        : 'Alert immediately for any single outgoing transaction of $formatted or more.';
  }
}

abstract interface class AlertRuleRepository {
  Future<List<AlertRule>> fetchRules();

  Future<AlertRule> upsertRule({
    required AlertRuleType type,
    String? accountId,
    required BigInt thresholdMinor,
    required CurrencyCode currency,
    required bool isActive,
    int? daysBefore,
  });

  Future<bool> deleteRule(String ruleId);
}

