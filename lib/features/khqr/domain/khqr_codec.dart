import 'dart:convert';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';

enum KhqrParseErrorCode {
  invalidFormat,
  invalidChecksum,
  unsupportedCurrency,
  expiredQr,
}

class KhqrParseFailure implements Exception {
  const KhqrParseFailure(this.code, [this.details]);

  final KhqrParseErrorCode code;
  final String? details;

  String localizedMessage(AppLocalizations l10n) {
    return switch (code) {
      KhqrParseErrorCode.invalidFormat => l10n.qrErrorInvalidFormat,
      KhqrParseErrorCode.invalidChecksum => l10n.qrErrorInvalidChecksum,
      KhqrParseErrorCode.unsupportedCurrency => l10n.qrErrorUnsupportedCurrency,
      KhqrParseErrorCode.expiredQr => l10n.qrErrorInvalidFormat,
    };
  }

  KhqrErrorCode toSuiteErrorCode() {
    return switch (code) {
      KhqrParseErrorCode.invalidFormat ||
      KhqrParseErrorCode.invalidChecksum =>
        KhqrErrorCode.invalidKhqr,
      KhqrParseErrorCode.unsupportedCurrency => KhqrErrorCode.unsupportedQr,
      KhqrParseErrorCode.expiredQr => KhqrErrorCode.expiredQr,
    };
  }

  @override
  String toString() => 'KhqrParseFailure($code, details: $details)';
}

/// Decoded internal Demo Bank EMVCo / KHQR payload.
class KhqrPayload {
  const KhqrPayload({
    required this.accountNo,
    required this.currency,
    required this.merchantName,
    required this.isDynamic,
    required this.rawPayload,
    this.amount,
    this.merchantCity,
    this.scheme = KhqrScheme.khqr,
    this.expiresAt,
    this.gui,
  });

  final String accountNo;
  final CurrencyCode currency;
  final String merchantName;
  final bool isDynamic;
  final String rawPayload;
  final Money? amount;
  final String? merchantCity;
  final KhqrScheme scheme;
  final DateTime? expiresAt;
  final String? gui;

  /// Resolves partner bank code from Tag 29 subtag 00 GUI (`mybank@khqr` -> `MYBANK`).
  String? get resolvedBankCode {
    final cleanGui = gui?.trim().toLowerCase();
    if (cleanGui == null || cleanGui.isEmpty) return null;
    if (cleanGui == 'demobank@khqr') return 'DEMOBANK';
    if (cleanGui == 'mybank@khqr') return 'MYBANK';
    if (cleanGui.endsWith('@khqr')) {
      return cleanGui.split('@').first.toUpperCase();
    }
    return null;
  }

  bool get isPartnerBankQr {
    final code = resolvedBankCode;
    return code != null && code != 'DEMOBANK' && code != 'DEMO';
  }

  String get formattedAccountNo {
    if (accountNo.length != 9) return accountNo;
    return '${accountNo.substring(0, 3)} ${accountNo.substring(3, 6)} ${accountNo.substring(6, 9)}';
  }
}

/// Internal EMVCo / KHQR TLV encoder, decoder, and CRC-16/CCITT validator.
abstract final class KhqrCodec {
  static const String _globalUniqueId = 'demobank@khqr';

  static String encode({
    required String accountNo,
    required CurrencyCode currency,
    required String merchantName,
    Money? amount,
    String merchantCity = 'Phnom Penh',
    String gui = _globalUniqueId,
  }) {
    final cleanAccountNo = accountNo.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^\d{9}$').hasMatch(cleanAccountNo)) {
      throw ArgumentError.value(accountNo, 'accountNo', 'Must be 9 digits');
    }
    if (amount != null && amount.currency != currency) {
      throw ArgumentError('Amount currency does not match QR currency');
    }

    final hasAmount = amount != null && amount.minorUnits > BigInt.zero;
    final cleanMerchant = _clampUtf8(
      merchantName.trim().isEmpty ? 'Demo Bank User' : merchantName.trim(),
      25,
    );
    final cleanCity = _clampUtf8(
      merchantCity.trim().isEmpty ? 'Phnom Penh' : merchantCity.trim(),
      15,
    );

    final merchantAccountInfo = StringBuffer()
      ..write(_tlv('00', gui))
      ..write(_tlv('01', cleanAccountNo));

    final body = StringBuffer()
      ..write(_tlv('00', '01'))
      ..write(_tlv('01', hasAmount ? '12' : '11'))
      ..write(_tlv('29', merchantAccountInfo.toString()))
      ..write(_tlv('52', '5999'))
      ..write(_tlv('53', currency.isoNumeric));

    if (hasAmount) {
      body.write(_tlv('54', _formatTag54Amount(amount)));
    }

    body
      ..write(_tlv('58', 'KH'))
      ..write(_tlv('59', cleanMerchant))
      ..write(_tlv('60', cleanCity))
      ..write('6304');

    final payloadWithoutCrc = body.toString();
    final crc = crc16Ccitt(utf8.encode(payloadWithoutCrc));
    final crcHex = crc.toRadixString(16).toUpperCase().padLeft(4, '0');
    return '$payloadWithoutCrc$crcHex';
  }

  static KhqrPayload decode(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length < 16) {
      throw const KhqrParseFailure(
        KhqrParseErrorCode.invalidFormat,
        'Payload too short',
      );
    }

    final tags = _parseTlv(trimmed);
    final crcValue = tags['63'];
    if (crcValue == null || !RegExp(r'^[0-9A-Fa-f]{4}$').hasMatch(crcValue)) {
      throw const KhqrParseFailure(
        KhqrParseErrorCode.invalidFormat,
        'Missing or malformed CRC tag 63',
      );
    }

    if (!trimmed.toUpperCase().endsWith('6304${crcValue.toUpperCase()}')) {
      throw const KhqrParseFailure(
        KhqrParseErrorCode.invalidFormat,
        'Tag 63 must appear at the end of payload',
      );
    }

    final withoutCrcDigits = trimmed.substring(0, trimmed.length - 4);
    final expectedCrc = crc16Ccitt(utf8.encode(withoutCrcDigits))
        .toRadixString(16)
        .toUpperCase()
        .padLeft(4, '0');
    if (crcValue.toUpperCase() != expectedCrc) {
      throw KhqrParseFailure(
        KhqrParseErrorCode.invalidChecksum,
        'Expected $expectedCrc but got $crcValue',
      );
    }

    if (tags['00'] != '01') {
      throw const KhqrParseFailure(
        KhqrParseErrorCode.invalidFormat,
        'Unsupported payload format indicator',
      );
    }

    final currencyCodeRaw = tags['53'];
    final currency = switch (currencyCodeRaw) {
      '840' => CurrencyCode.usd,
      '116' => CurrencyCode.khr,
      null => throw const KhqrParseFailure(
          KhqrParseErrorCode.invalidFormat,
          'Missing currency tag 53',
        ),
      _ => throw KhqrParseFailure(
          KhqrParseErrorCode.unsupportedCurrency,
          'Unsupported currency $currencyCodeRaw',
        ),
    };

    final merchantTemplate = tags['29'] ?? tags['30'];
    if (merchantTemplate == null || merchantTemplate.isEmpty) {
      throw const KhqrParseFailure(
        KhqrParseErrorCode.invalidFormat,
        'Missing merchant account tag 29/30',
      );
    }
    final merchantSubTags = _parseTlv(merchantTemplate);
    final accountNo = merchantSubTags['01']?.trim();
    if (accountNo == null || !RegExp(r'^\d{9}$').hasMatch(accountNo)) {
      throw const KhqrParseFailure(
        KhqrParseErrorCode.invalidFormat,
        'Missing or invalid 9-digit account number in subtag 01',
      );
    }

    Money? amount;
    final rawAmount = tags['54']?.trim();
    if (rawAmount != null && rawAmount.isNotEmpty) {
      try {
        amount = Money.parse(rawAmount, currency);
      } on FormatException {
        throw const KhqrParseFailure(
          KhqrParseErrorCode.invalidFormat,
          'Malformed tag 54 amount',
        );
      }
      if (amount.minorUnits <= BigInt.zero) {
        throw const KhqrParseFailure(
          KhqrParseErrorCode.invalidFormat,
          'Amount must be positive',
        );
      }
    }

    final pointOfInitiation = tags['01'];
    final isDynamic = pointOfInitiation == '12' || amount != null;
    final merchantName = (tags['59'] ?? '').trim();

    final guiLower = (merchantSubTags['00'] ?? '').toLowerCase();
    final scheme = guiLower.contains('bakong')
        ? KhqrScheme.bakong
        : (guiLower.contains('khqr') || tags['58'] == 'KH')
            ? KhqrScheme.khqr
            : KhqrScheme.unknown;

    DateTime? expiresAt;
    final rawExpiry = tags['99'];
    if (rawExpiry != null && rawExpiry.isNotEmpty) {
      final subExp = _parseTlvSafe(rawExpiry);
      final ms = int.tryParse(subExp['01'] ?? '');
      if (ms != null) {
        expiresAt = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
        if (expiresAt.isBefore(DateTime.now().toUtc())) {
          throw const KhqrParseFailure(
            KhqrParseErrorCode.expiredQr,
            'QR payload has expired',
          );
        }
      }
    }

    return KhqrPayload(
      accountNo: accountNo,
      currency: currency,
      merchantName: merchantName.isEmpty ? accountNo : merchantName,
      isDynamic: isDynamic,
      rawPayload: trimmed,
      amount: amount,
      merchantCity: tags['60']?.trim(),
      scheme: scheme,
      expiresAt: expiresAt,
      gui: guiLower.isEmpty ? null : guiLower,
    );
  }

  static Map<String, String> _parseTlvSafe(String raw) {
    try {
      return _parseTlv(raw);
    } catch (_) {
      return const {};
    }
  }

  /// CRC-16/CCITT-FALSE (`poly = 0x1021`, `init = 0xFFFF`, `xorOut = 0x0000`).
  static int crc16Ccitt(List<int> bytes) {
    var crc = 0xFFFF;
    for (final byte in bytes) {
      crc ^= (byte & 0xFF) << 8;
      for (var i = 0; i < 8; i++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }
    return crc;
  }

  static String _formatTag54Amount(Money amount) {
    final full = amount.toDecimalString();
    if (amount.currency == CurrencyCode.khr && full.endsWith('.00')) {
      return full.substring(0, full.length - 3);
    }
    return full;
  }

  static String _tlv(String tag, String value) {
    final byteLen = utf8.encode(value).length;
    if (byteLen > 99) {
      throw ArgumentError('TLV value too long for tag $tag ($byteLen bytes)');
    }
    return '$tag${byteLen.toString().padLeft(2, '0')}$value';
  }

  static String _clampUtf8(String input, int maxBytes) {
    final bytes = utf8.encode(input);
    if (bytes.length <= maxBytes) return input;
    var end = maxBytes;
    while (end > 0 && (bytes[end] & 0xC0) == 0x80) {
      end--;
    }
    return utf8.decode(bytes.sublist(0, end), allowMalformed: false);
  }

  static Map<String, String> _parseTlv(String raw) {
    final bytes = utf8.encode(raw);
    final result = <String, String>{};
    var offset = 0;

    while (offset < bytes.length) {
      if (offset + 4 > bytes.length) {
        throw const KhqrParseFailure(
          KhqrParseErrorCode.invalidFormat,
          'Truncated TLV header',
        );
      }
      final tag = ascii.decode(bytes.sublist(offset, offset + 2), allowInvalid: true);
      final lenStr =
          ascii.decode(bytes.sublist(offset + 2, offset + 4), allowInvalid: true);
      final len = int.tryParse(lenStr);
      if (!RegExp(r'^\d{2}$').hasMatch(tag) || len == null || len < 0) {
        throw KhqrParseFailure(
          KhqrParseErrorCode.invalidFormat,
          'Invalid tag or length at offset $offset',
        );
      }
      offset += 4;
      if (offset + len > bytes.length) {
        throw KhqrParseFailure(
          KhqrParseErrorCode.invalidFormat,
          'TLV value extends past end for tag $tag',
        );
      }
      final value = utf8.decode(
        bytes.sublist(offset, offset + len),
        allowMalformed: false,
      );
      result[tag] = value;
      offset += len;
    }

    return result;
  }
}

