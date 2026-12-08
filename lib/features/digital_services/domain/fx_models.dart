import 'package:flutter/foundation.dart';
import 'package:demo_bank_app/core/utils/money.dart';

/// Represents a locked, time-limited exchange rate quote.
@immutable
class FxQuote {
  final String quoteId;
  final String fromCurrency;
  final String toCurrency;
  final double fromAmount;
  final double toAmount;
  final BigInt fromAmountMinor;
  final BigInt toAmountMinor;
  final BigInt rateScaled;
  final double rate;
  final BigInt feeMinor;
  final int spreadBp;
  final DateTime expiresAt;
  final int secondsRemaining;

  const FxQuote({
    required this.quoteId,
    required this.fromCurrency,
    required this.toCurrency,
    required this.fromAmount,
    required this.toAmount,
    required this.fromAmountMinor,
    required this.toAmountMinor,
    required this.rateScaled,
    required this.rate,
    required this.feeMinor,
    required this.spreadBp,
    required this.expiresAt,
    this.secondsRemaining = 60,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  String get formattedRate {
    if (toCurrency == 'KHR' || toCurrency == 'JPY') {
      return rate.toStringAsFixed(0);
    }
    return rate.toStringAsFixed(4);
  }

  String get formattedFromAmount {
    final code = CurrencyCode.fromIso(fromCurrency);
    return Money.fromMinor(fromAmountMinor, code).formatBanking();
  }

  String get formattedToAmount {
    final code = CurrencyCode.fromIso(toCurrency);
    return Money.fromMinor(toAmountMinor, code).formatBanking();
  }

  factory FxQuote.fromJson(Map<String, dynamic> json) {
    final expAt = json['expires_at'] != null
        ? DateTime.tryParse(json['expires_at'].toString()) ??
            DateTime.now().add(const Duration(seconds: 60))
        : DateTime.now().add(const Duration(seconds: 60));

    final rateScaled = BigInt.parse(json['rate_scaled']?.toString() ?? '1000000');
    final rateDouble = (json['rate'] as num?)?.toDouble() ??
        (rateScaled.toDouble() / 1000000.0);

    return FxQuote(
      quoteId: json['quote_id'] as String? ?? '',
      fromCurrency: json['from_currency'] as String? ?? 'USD',
      toCurrency: json['to_currency'] as String? ?? 'KHR',
      fromAmount: (json['from_amount'] as num?)?.toDouble() ?? 0.0,
      toAmount: (json['to_amount'] as num?)?.toDouble() ?? 0.0,
      fromAmountMinor: BigInt.parse(json['from_amount_minor']?.toString() ?? '0'),
      toAmountMinor: BigInt.parse(json['to_amount_minor']?.toString() ?? '0'),
      rateScaled: rateScaled,
      rate: rateDouble,
      feeMinor: BigInt.parse(json['fee_minor']?.toString() ?? '0'),
      spreadBp: (json['spread_bp'] as num?)?.toInt() ?? 40,
      expiresAt: expAt,
      secondsRemaining: (json['seconds_remaining'] as num?)?.toInt() ?? 60,
    );
  }
}

/// Result returned after executing an atomic FX conversion.
@immutable
class FxConversionResult {
  final String conversionId;
  final String fromCurrency;
  final String toCurrency;
  final double fromAmount;
  final double toAmount;
  final BigInt rateScaled;
  final double rate;
  final String? transactionOutId;
  final String? transactionInId;
  final DateTime createdAt;
  final bool idempotentReplay;

  const FxConversionResult({
    required this.conversionId,
    required this.fromCurrency,
    required this.toCurrency,
    required this.fromAmount,
    required this.toAmount,
    required this.rateScaled,
    required this.rate,
    this.transactionOutId,
    this.transactionInId,
    required this.createdAt,
    this.idempotentReplay = false,
  });

  factory FxConversionResult.fromJson(Map<String, dynamic> json) {
    final rateScaled = BigInt.parse(json['rate_scaled']?.toString() ?? '1000000');
    final rate = (json['rate'] as num?)?.toDouble() ??
        (rateScaled.toDouble() / 1000000.0);

    return FxConversionResult(
      conversionId: json['conversion_id'] as String? ?? '',
      fromCurrency: json['from_currency'] as String? ?? 'USD',
      toCurrency: json['to_currency'] as String? ?? 'KHR',
      fromAmount: (json['from_amount'] as num?)?.toDouble() ?? 0.0,
      toAmount: (json['to_amount'] as num?)?.toDouble() ?? 0.0,
      rateScaled: rateScaled,
      rate: rate,
      transactionOutId: json['transaction_out_id'] as String?,
      transactionInId: json['transaction_in_id'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      idempotentReplay: json['idempotent_replay'] as bool? ?? false,
    );
  }
}

/// Item in conversion history list.
@immutable
class FxConversionHistoryItem {
  final String id;
  final String fromCurrency;
  final String toCurrency;
  final double fromAmount;
  final double toAmount;
  final BigInt rateScaled;
  final DateTime createdAt;

  const FxConversionHistoryItem({
    required this.id,
    required this.fromCurrency,
    required this.toCurrency,
    required this.fromAmount,
    required this.toAmount,
    required this.rateScaled,
    required this.createdAt,
  });

  double get rate => rateScaled.toDouble() / 1000000.0;

  factory FxConversionHistoryItem.fromJson(Map<String, dynamic> json) {
    return FxConversionHistoryItem(
      id: json['id'] as String? ?? '',
      fromCurrency: json['from_currency'] as String? ?? 'USD',
      toCurrency: json['to_currency'] as String? ?? 'KHR',
      fromAmount: (json['from_amount'] as num?)?.toDouble() ?? 0.0,
      toAmount: (json['to_amount'] as num?)?.toDouble() ?? 0.0,
      rateScaled: BigInt.parse(json['rate_scaled']?.toString() ?? '1000000'),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

