import 'package:demo_bank_app/core/utils/money.dart';

class TransferLimit {
  const TransferLimit({
    required this.userId,
    required this.currency,
    required this.dailyLimit,
    required this.perTransactionLimit,
    required this.usedToday,
  });

  factory TransferLimit.fromMap(Map<String, dynamic> map, {BigInt? usedTodayMinor}) {
    final currency = CurrencyCode.fromCode(map['currency'] as String);
    final dailyMinor = BigInt.from(map['daily_limit_minor'] as num? ?? 50000000);
    final perTxMinor = BigInt.from(map['per_transaction_limit_minor'] as num? ?? 10000000);

    return TransferLimit(
      userId: (map['user_id'] as String?) ?? '',
      currency: currency,
      dailyLimit: Money.fromMinorUnits(dailyMinor, currency),
      perTransactionLimit: Money.fromMinorUnits(perTxMinor, currency),
      usedToday: Money.fromMinorUnits(usedTodayMinor ?? BigInt.zero, currency),
    );
  }

  factory TransferLimit.defaultLimit(CurrencyCode currency, {String userId = ''}) {
    final dailyMinor = currency == CurrencyCode.usd
        ? BigInt.from(500000) // $5,000.00
        : BigInt.from(2000000000); // 20,000,000.00 KHR
    final perTxMinor = currency == CurrencyCode.usd
        ? BigInt.from(100000) // $1,000.00
        : BigInt.from(400000000); // 4,000,000.00 KHR

    return TransferLimit(
      userId: userId,
      currency: currency,
      dailyLimit: Money.fromMinorUnits(dailyMinor, currency),
      perTransactionLimit: Money.fromMinorUnits(perTxMinor, currency),
      usedToday: Money.fromMinorUnits(BigInt.zero, currency),
    );
  }

  final String userId;
  final CurrencyCode currency;
  final Money dailyLimit;
  final Money perTransactionLimit;
  final Money usedToday;

  Money get remainingDailyLimit {
    final remainingMinor = dailyLimit.minorUnits - usedToday.minorUnits;
    if (remainingMinor <= BigInt.zero) {
      return Money.fromMinorUnits(BigInt.zero, currency);
    }
    return Money.fromMinorUnits(remainingMinor, currency);
  }

  bool canTransfer(Money amount) {
    if (amount.currency != currency) return false;
    if (amount.minorUnits > perTransactionLimit.minorUnits) return false;
    if (usedToday.minorUnits + amount.minorUnits > dailyLimit.minorUnits) return false;
    return true;
  }
}

