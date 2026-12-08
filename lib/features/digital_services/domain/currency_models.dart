import 'package:flutter/foundation.dart';
import 'package:demo_bank_app/core/utils/money.dart';

/// Represents a currency supported by the banking system.
@immutable
class CurrencyInfo {
  final String code;
  final String nameKm;
  final String nameEn;
  final String symbol;
  final int minorUnitExponent;
  final bool isActive;
  final String? flagEmoji;
  final int sortOrder;

  const CurrencyInfo({
    required this.code,
    required this.nameKm,
    required this.nameEn,
    required this.symbol,
    this.minorUnitExponent = 2,
    this.isActive = true,
    this.flagEmoji,
    this.sortOrder = 0,
  });

  factory CurrencyInfo.fromJson(Map<String, dynamic> json) {
    return CurrencyInfo(
      code: json['code'] as String? ?? 'USD',
      nameKm: json['name_km'] as String? ?? '',
      nameEn: json['name_en'] as String? ?? '',
      symbol: json['symbol'] as String? ?? '\$',
      minorUnitExponent: (json['minor_unit_exponent'] as num?)?.toInt() ?? 2,
      isActive: json['is_active'] as bool? ?? true,
      flagEmoji: json['flag_emoji'] as String?,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'name_km': nameKm,
        'name_en': nameEn,
        'symbol': symbol,
        'minor_unit_exponent': minorUnitExponent,
        'is_active': isActive,
        'flag_emoji': flagEmoji,
        'sort_order': sortOrder,
      };
}

/// Represents an active foreign exchange rate with scaled integer rates (scale 1e6).
@immutable
class FxRate {
  final String baseCurrency;
  final String quoteCurrency;
  final String nameKm;
  final String nameEn;
  final String symbol;
  final String? flagEmoji;
  final int minorUnitExponent;
  final BigInt midRateScaled;
  final BigInt buyRateScaled;
  final BigInt sellRateScaled;
  final int buySpreadBp;
  final int sellSpreadBp;
  final DateTime validFrom;

  const FxRate({
    required this.baseCurrency,
    required this.quoteCurrency,
    required this.nameKm,
    required this.nameEn,
    required this.symbol,
    this.flagEmoji,
    this.minorUnitExponent = 2,
    required this.midRateScaled,
    required this.buyRateScaled,
    required this.sellRateScaled,
    required this.buySpreadBp,
    required this.sellSpreadBp,
    required this.validFrom,
  });

  /// Scale factor used in calculations (1,000,000)
  static const double scaleFactor = 1000000.0;

  /// Human-friendly display rates
  double get midRate => midRateScaled.toDouble() / scaleFactor;
  double get buyRate => buyRateScaled.toDouble() / scaleFactor;
  double get sellRate => sellRateScaled.toDouble() / scaleFactor;

  /// Formatted rate string with appropriate decimal precision
  String formatRate(double rate) {
    if (quoteCurrency == 'KHR' || quoteCurrency == 'JPY') {
      return rate.toStringAsFixed(0);
    }
    return rate.toStringAsFixed(4);
  }

  factory FxRate.fromJson(Map<String, dynamic> json) {
    return FxRate(
      baseCurrency: json['base_currency'] as String? ?? 'USD',
      quoteCurrency: json['quote_currency'] as String? ?? 'KHR',
      nameKm: json['name_km'] as String? ?? '',
      nameEn: json['name_en'] as String? ?? '',
      symbol: json['symbol'] as String? ?? '',
      flagEmoji: json['flag_emoji'] as String?,
      minorUnitExponent: (json['minor_unit_exponent'] as num?)?.toInt() ?? 2,
      midRateScaled: BigInt.parse(json['mid_rate_scaled']?.toString() ?? '0'),
      buyRateScaled: BigInt.parse(json['buy_rate_scaled']?.toString() ?? '0'),
      sellRateScaled: BigInt.parse(json['sell_rate_scaled']?.toString() ?? '0'),
      buySpreadBp: (json['buy_spread_bp'] as num?)?.toInt() ?? 50,
      sellSpreadBp: (json['sell_spread_bp'] as num?)?.toInt() ?? 50,
      validFrom: json['valid_from'] != null
          ? DateTime.tryParse(json['valid_from'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// A historical data point for FX charts.
@immutable
class RateHistoryPoint {
  final DateTime dayDate;
  final BigInt midRateScaled;
  final BigInt buyRateScaled;
  final BigInt sellRateScaled;

  const RateHistoryPoint({
    required this.dayDate,
    required this.midRateScaled,
    required this.buyRateScaled,
    required this.sellRateScaled,
  });

  double get midRate => midRateScaled.toDouble() / FxRate.scaleFactor;
  double get buyRate => buyRateScaled.toDouble() / FxRate.scaleFactor;
  double get sellRate => sellRateScaled.toDouble() / FxRate.scaleFactor;

  factory RateHistoryPoint.fromJson(Map<String, dynamic> json) {
    return RateHistoryPoint(
      dayDate: json['day_date'] != null
          ? DateTime.tryParse(json['day_date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      midRateScaled: BigInt.parse(json['mid_rate_scaled']?.toString() ?? '0'),
      buyRateScaled: BigInt.parse(json['buy_rate_scaled']?.toString() ?? '0'),
      sellRateScaled: BigInt.parse(json['sell_rate_scaled']?.toString() ?? '0'),
    );
  }
}

/// Account item returned inside the multi-currency overview.
@immutable
class MultiCurrencyAccountItem {
  final String id;
  final String accountNo;
  final String currency;
  final String currencyNameKm;
  final String currencyNameEn;
  final String currencySymbol;
  final String? currencyFlag;
  final int minorUnitExponent;
  final double balance;
  final BigInt balanceMinor;
  final String type;
  final String status;
  final DateTime createdAt;

  const MultiCurrencyAccountItem({
    required this.id,
    required this.accountNo,
    required this.currency,
    required this.currencyNameKm,
    required this.currencyNameEn,
    required this.currencySymbol,
    this.currencyFlag,
    required this.minorUnitExponent,
    required this.balance,
    required this.balanceMinor,
    required this.type,
    required this.status,
    required this.createdAt,
  });

  /// Formatted balance string using the app's standard Money formatting
  String get formattedBalance {
    final code = CurrencyCode.fromIso(currency);
    final money = Money.fromMinor(balanceMinor, code);
    return money.formatBanking();
  }

  /// Masked account number (e.g. "•••• 5678")
  String get maskedAccountNo {
    if (accountNo.length >= 4) {
      return '•••• ${accountNo.substring(accountNo.length - 4)}';
    }
    return accountNo;
  }

  factory MultiCurrencyAccountItem.fromJson(Map<String, dynamic> json) {
    return MultiCurrencyAccountItem(
      id: json['id'] as String? ?? '',
      accountNo: json['account_no'] as String? ?? '',
      currency: json['currency'] as String? ?? 'USD',
      currencyNameKm: json['currency_name_km'] as String? ?? '',
      currencyNameEn: json['currency_name_en'] as String? ?? '',
      currencySymbol: json['currency_symbol'] as String? ?? '',
      currencyFlag: json['currency_flag'] as String?,
      minorUnitExponent: (json['minor_unit_exponent'] as num?)?.toInt() ?? 2,
      balance: (json['balance'] as num?)?.toDouble() ?? 0.0,
      balanceMinor: BigInt.parse(json['balance_minor']?.toString() ?? '0'),
      type: json['type'] as String? ?? 'savings',
      status: json['status'] as String? ?? 'active',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// Accounts grouped together under the same currency.
@immutable
class CurrencyAccountGroup {
  final String currency;
  final String nameKm;
  final String nameEn;
  final String symbol;
  final String? flagEmoji;
  final int minorUnitExponent;
  final BigInt totalBalanceMinor;
  final List<MultiCurrencyAccountItem> accounts;

  const CurrencyAccountGroup({
    required this.currency,
    required this.nameKm,
    required this.nameEn,
    required this.symbol,
    this.flagEmoji,
    required this.minorUnitExponent,
    required this.totalBalanceMinor,
    required this.accounts,
  });

  String get formattedTotalBalance {
    final code = CurrencyCode.fromIso(currency);
    return Money.fromMinor(totalBalanceMinor, code).formatBanking();
  }
}

/// Overview response containing per-currency groups, approximate total in base currency, and disclaimer.
@immutable
class MultiCurrencyOverview {
  final String userId;
  final String estimateBaseCurrency;
  final BigInt approxTotalBaseMinor;
  final String estimateDisclaimerKm;
  final String estimateDisclaimerEn;
  final List<MultiCurrencyAccountItem> accounts;
  final List<CurrencyAccountGroup> groups;

  const MultiCurrencyOverview({
    required this.userId,
    required this.estimateBaseCurrency,
    required this.approxTotalBaseMinor,
    required this.estimateDisclaimerKm,
    required this.estimateDisclaimerEn,
    required this.accounts,
    required this.groups,
  });

  /// Formatted approximate total in user's base display currency.
  String get formattedApproxTotal {
    final code = CurrencyCode.fromIso(estimateBaseCurrency);
    return Money.fromMinor(approxTotalBaseMinor, code).formatBanking();
  }

  factory MultiCurrencyOverview.fromJson(Map<String, dynamic> json) {
    final rawAccounts = (json['accounts'] as List<dynamic>? ?? [])
        .map((a) => MultiCurrencyAccountItem.fromJson(a as Map<String, dynamic>))
        .toList();

    // Group accounts by currency
    final map = <String, List<MultiCurrencyAccountItem>>{};
    for (final acc in rawAccounts) {
      map.putIfAbsent(acc.currency, () => []).add(acc);
    }

    final groups = map.entries.map((entry) {
      final first = entry.value.first;
      final total = entry.value.fold<BigInt>(
        BigInt.zero,
        (acc, item) => acc + item.balanceMinor,
      );
      return CurrencyAccountGroup(
        currency: entry.key,
        nameKm: first.currencyNameKm,
        nameEn: first.currencyNameEn,
        symbol: first.currencySymbol,
        flagEmoji: first.currencyFlag,
        minorUnitExponent: first.minorUnitExponent,
        totalBalanceMinor: total,
        accounts: entry.value,
      );
    }).toList();

    return MultiCurrencyOverview(
      userId: json['user_id'] as String? ?? '',
      estimateBaseCurrency: json['estimate_base_currency'] as String? ?? 'USD',
      approxTotalBaseMinor: BigInt.parse(json['approx_total_base_minor']?.toString() ?? '0'),
      estimateDisclaimerKm: json['estimate_disclaimer_km'] as String? ??
          'ការប៉ាន់ស្មានតែប៉ុណ្ណោះ មិនមែនជាការប្តូរប្រាក់ជាក់ស្តែងឡើយ',
      estimateDisclaimerEn: json['estimate_disclaimer_en'] as String? ??
          'Estimate only, not an actual conversion',
      accounts: rawAccounts,
      groups: groups,
    );
  }
}

/// User's preferred currency preferences for display and payments.
@immutable
class UserCurrencyPreference {
  final String userId;
  final String baseDisplayCurrency;
  final String defaultPaymentCurrency;

  const UserCurrencyPreference({
    required this.userId,
    required this.baseDisplayCurrency,
    required this.defaultPaymentCurrency,
  });

  factory UserCurrencyPreference.fromJson(Map<String, dynamic> json) {
    return UserCurrencyPreference(
      userId: json['user_id'] as String? ?? '',
      baseDisplayCurrency: json['base_display_currency'] as String? ?? 'USD',
      defaultPaymentCurrency: json['default_payment_currency'] as String? ?? 'USD',
    );
  }
}
