import 'package:demo_bank_app/core/utils/money.dart';

enum InterestPayoutFrequency {
  monthly,
  quarterly;

  static InterestPayoutFrequency fromRaw(String? raw) {
    return switch (raw?.toLowerCase()) {
      'quarterly' => InterestPayoutFrequency.quarterly,
      _ => InterestPayoutFrequency.monthly,
    };
  }

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      InterestPayoutFrequency.monthly => isKm ? 'ប្រចាំខែ' : 'Monthly',
      InterestPayoutFrequency.quarterly => isKm ? 'ប្រចាំត្រីមាស' : 'Quarterly',
    };
  }
}

/// DEMO-ONLY savings product definition backed by `public.savings_products`.
class SavingsProduct {
  const SavingsProduct({
    required this.id,
    required this.code,
    required this.nameKm,
    required this.nameEn,
    required this.currency,
    required this.annualRateBp,
    required this.minOpening,
    required this.minBalance,
    required this.interestPayout,
    this.isActive = true,
  });

  factory SavingsProduct.fromMap(Map<String, dynamic> map) {
    final currency = CurrencyCode.fromCode(map['currency'] as String);
    return SavingsProduct(
      id: map['id'] as String,
      code: (map['code'] as String?) ?? '',
      nameKm: (map['name_km'] as String?) ?? '',
      nameEn: (map['name_en'] as String?) ?? '',
      currency: currency,
      annualRateBp: (map['annual_rate_bp'] as num?)?.toInt() ?? 0,
      minOpening: Money.fromMinorUnits(
        BigInt.from((map['min_opening_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      minBalance: Money.fromMinorUnits(
        BigInt.from((map['min_balance_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      interestPayout: InterestPayoutFrequency.fromRaw(
        map['interest_payout'] as String?,
      ),
      isActive: (map['is_active'] as bool?) ?? true,
    );
  }

  final String id;
  final String code;
  final String nameKm;
  final String nameEn;
  final CurrencyCode currency;

  /// Annual interest rate in basis points (e.g. 450 = 4.50% APR).
  final int annualRateBp;

  final Money minOpening;
  final Money minBalance;
  final InterestPayoutFrequency interestPayout;
  final bool isActive;

  String localizedName({required bool isKm}) =>
      isKm && nameKm.isNotEmpty ? nameKm : nameEn;

  /// Exact formatted APR string without float drift (e.g. `475` -> `"4.75%"`).
  String get aprDisplay {
    final whole = annualRateBp ~/ 100;
    final frac = (annualRateBp % 100).toString().padLeft(2, '0');
    return '$whole.$frac%';
  }
}

