// lib/core/utils/money.dart
import 'package:intl/intl.dart';

/// Supported currencies in the Demo Bank app (Digital Services Multi-Currency).
enum CurrencyCode {
  usd('USD', r'$', '840', 2, 'US Dollar', 'ដុល្លារអាមេរិក', '🇺🇸'),
  khr('KHR', '៛', '116', 0, 'Khmer Riel', 'រៀលខ្មែរ', '🇰🇭'),
  thb('THB', '฿', '764', 2, 'Thai Baht', 'បាតថៃ', '🇹🇭'),
  eur('EUR', '€', '978', 2, 'Euro', 'អឺរ៉ូ', '🇪🇺'),
  cny('CNY', '¥', '156', 2, 'Chinese Yuan', 'យ័នចិន', '🇨🇳'),
  sgd('SGD', r'S$', '702', 2, 'Singapore Dollar', 'ដុល្លារសិង្ហបុរី', '🇸🇬'),
  gbp('GBP', '£', '826', 2, 'British Pound', 'ផោនអង់គ្លេស', '🇬🇧'),
  jpy('JPY', '¥', '392', 0, 'Japanese Yen', 'យ៉េនជប៉ុន', '🇯🇵');

  const CurrencyCode(
    this.code,
    this.symbol,
    this.isoNumeric,
    this.minorUnitExponent,
    this.nameEn,
    this.nameKm,
    this.flagEmoji,
  );

  final String code;
  final String symbol;
  final String isoNumeric;
  final int minorUnitExponent;
  final String nameEn;
  final String nameKm;
  final String flagEmoji;

  static CurrencyCode fromCode(String raw) {
    return switch (raw.toUpperCase()) {
      'USD' => CurrencyCode.usd,
      'KHR' => CurrencyCode.khr,
      'THB' => CurrencyCode.thb,
      'EUR' => CurrencyCode.eur,
      'CNY' => CurrencyCode.cny,
      'SGD' => CurrencyCode.sgd,
      'GBP' => CurrencyCode.gbp,
      'JPY' => CurrencyCode.jpy,
      _ => throw ArgumentError.value(raw, 'raw', 'Unsupported currency code: $raw'),
    };
  }

  static CurrencyCode fromIso(String raw) => fromCode(raw);
}

/// Exact monetary value stored in integer minor units (1/100th of major unit)
/// to match Postgres `NUMERIC(18,2)` without floating-point rounding errors.
class Money implements Comparable<Money> {
  const Money._({
    required this.minorUnits,
    required this.currency,
  });

  /// Creates [Money] from integer minor units (e.g. 100000 = 1000.00).
  factory Money.fromMinorUnits(BigInt minorUnits, CurrencyCode currency) {
    return Money._(minorUnits: minorUnits, currency: currency);
  }

  /// Alias for [fromMinorUnits].
  factory Money.fromMinor(BigInt minorUnits, CurrencyCode currency) {
    return Money._(minorUnits: minorUnits, currency: currency);
  }

  /// Parses a decimal string such as `"1000.00"` or `"4000000"` without
  /// converting through floating-point numbers.
  factory Money.parse(String raw, CurrencyCode currency) {
    final trimmed = raw.trim().replaceAll(',', '');
    final match = RegExp(r'^(-)?(\d+)(?:\.(\d+))?$').firstMatch(trimmed);
    if (match == null) {
      throw FormatException('Invalid money format: "$raw"');
    }

    final isNegative = match.group(1) != null;
    final wholePart = match.group(2)!;
    final fracPart = match.group(3) ?? '';

    if (fracPart.length > 2) {
      throw FormatException('Money supports at most 2 decimal places: "$raw"');
    }

    final paddedFrac = fracPart.padRight(2, '0');
    final unsignedMinor = BigInt.parse('$wholePart$paddedFrac');
    return Money._(
      minorUnits: isNegative ? -unsignedMinor : unsignedMinor,
      currency: currency,
    );
  }

  /// Parses [raw] into [Money], returning `null` if invalid.
  static Money? tryParse(String raw, CurrencyCode currency) {
    try {
      return Money.parse(raw, currency);
    } on FormatException {
      return null;
    }
  }

  final BigInt minorUnits;
  final CurrencyCode currency;

  static final BigInt _hundred = BigInt.from(100);

  bool get isNegative => minorUnits.isNegative;
  bool get isZero => minorUnits == BigInt.zero;

  Money operator +(Money other) {
    _assertSameCurrency(other);
    return Money._(
      minorUnits: minorUnits + other.minorUnits,
      currency: currency,
    );
  }

  Money operator -(Money other) {
    _assertSameCurrency(other);
    return Money._(
      minorUnits: minorUnits - other.minorUnits,
      currency: currency,
    );
  }

  void _assertSameCurrency(Money other) {
    if (currency != other.currency) {
      throw ArgumentError(
        'Currency mismatch: ${currency.code} vs ${other.currency.code}',
      );
    }
  }

  /// Returns an exact decimal string (`"1000.00"`) suitable for RPC/API payloads.
  String toDecimalString() {
    final sign = minorUnits.isNegative ? '-' : '';
    final abs = minorUnits.abs();
    final whole = abs ~/ _hundred;
    final frac = (abs % _hundred).toString().padLeft(2, '0');
    return '$sign$whole.$frac';
  }

  /// Formats the monetary value for display using grouping separators.
  ///
  /// Uses integer arithmetic so formatting never introduces float precision loss.
  String format({String locale = 'en'}) {
    final sign = minorUnits.isNegative ? '-' : '';
    final abs = minorUnits.abs();
    final whole = abs ~/ _hundred;
    final frac = abs % _hundred;

    final groupedWhole = _groupDigits(whole.toString(), locale: locale);
    if (currency == CurrencyCode.khr && frac == BigInt.zero) {
      return '$sign$groupedWhole ${currency.symbol}';
    }
    final fracStr = frac.toString().padLeft(2, '0');
    if (currency == CurrencyCode.usd) {
      return '$sign${currency.symbol}$groupedWhole.$fracStr';
    }
    return '$sign$groupedWhole.$fracStr ${currency.symbol}';
  }

  /// Formats exact monetary value per Core Banking & Multi-Currency module specifications:
  /// e.g. "1,250.00 USD", "៛ 5,000,000", "15,000 THB", "¥ 155 JPY".
  String formatBanking({String locale = 'en'}) {
    final sign = minorUnits.isNegative ? '-' : '';
    final abs = minorUnits.abs();
    final whole = abs ~/ _hundred;
    final frac = abs % _hundred;

    final groupedWhole = _groupDigits(whole.toString(), locale: locale);

    // KHR convention: symbol first, whole numbers
    if (currency == CurrencyCode.khr) {
      if (frac == BigInt.zero) {
        return '$sign${currency.symbol} $groupedWhole';
      }
      final fracStr = frac.toString().padLeft(2, '0');
      return '$sign${currency.symbol} $groupedWhole.$fracStr';
    }

    // JPY convention: symbol first, whole numbers
    if (currency == CurrencyCode.jpy) {
      if (frac == BigInt.zero) {
        return '$sign${currency.symbol} $groupedWhole';
      }
      final fracStr = frac.toString().padLeft(2, '0');
      return '$sign${currency.symbol} $groupedWhole.$fracStr';
    }

    // THB convention: if satang == 0, displays "15,000 THB" per bank specifications
    if (currency == CurrencyCode.thb && frac == BigInt.zero) {
      return '$sign$groupedWhole ${currency.code}';
    }

    final fracStr = frac.toString().padLeft(2, '0');
    return '$sign$groupedWhole.$fracStr ${currency.code}';
  }

  static String _groupDigits(String digits, {required String locale}) {
    String separator = ',';
    try {
      separator = NumberFormat.decimalPattern(locale).symbols.GROUP_SEP;
    } catch (_) {
      separator = ',';
    }
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final remaining = digits.length - i;
      if (i > 0 && remaining % 3 == 0) {
        buffer.write(separator);
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  @override
  int compareTo(Money other) {
    _assertSameCurrency(other);
    return minorUnits.compareTo(other.minorUnits);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Money &&
          runtimeType == other.runtimeType &&
          minorUnits == other.minorUnits &&
          currency == other.currency;

  @override
  int get hashCode => minorUnits.hashCode ^ currency.hashCode;

  @override
  String toString() => formatBanking();
}
