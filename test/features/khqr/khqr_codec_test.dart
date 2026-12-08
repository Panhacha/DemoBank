import 'dart:convert';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/khqr/domain/khqr_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CRC-16/CCITT-FALSE matches standard test vector 123456789 -> 0x29B1', () {
    final crc = KhqrCodec.crc16Ccitt(ascii.encode('123456789'));
    expect(crc, 0x29B1);
  });

  test('Encodes and decodes static USD and KHR KHQR payloads', () {
    final usdRaw = KhqrCodec.encode(
      accountNo: '333333333',
      currency: CurrencyCode.usd,
      merchantName: 'Dara Chan',
    );
    final usdDecoded = KhqrCodec.decode(usdRaw);
    expect(usdDecoded.accountNo, '333333333');
    expect(usdDecoded.currency, CurrencyCode.usd);
    expect(usdDecoded.merchantName, 'Dara Chan');
    expect(usdDecoded.isDynamic, isFalse);
    expect(usdDecoded.amount, isNull);

    final khrRaw = KhqrCodec.encode(
      accountNo: '777888999',
      currency: CurrencyCode.khr,
      merchantName: 'Sophea Shop',
    );
    final khrDecoded = KhqrCodec.decode(khrRaw);
    expect(khrDecoded.accountNo, '777888999');
    expect(khrDecoded.currency, CurrencyCode.khr);
    expect(khrDecoded.isDynamic, isFalse);
    expect(khrDecoded.amount, isNull);
  });

  test('Encodes and decodes dynamic USD and KHR KHQR payloads with exact Money', () {
    final usdRaw = KhqrCodec.encode(
      accountNo: '333333333',
      currency: CurrencyCode.usd,
      merchantName: 'Cafe Demo',
      amount: Money.parse('12.50', CurrencyCode.usd),
    );
    final usdDecoded = KhqrCodec.decode(usdRaw);
    expect(usdDecoded.isDynamic, isTrue);
    expect(usdDecoded.amount?.toDecimalString(), '12.50');
    expect(usdDecoded.currency, CurrencyCode.usd);

    final khrRaw = KhqrCodec.encode(
      accountNo: '777888999',
      currency: CurrencyCode.khr,
      merchantName: 'Noodle Shop',
      amount: Money.parse('50000', CurrencyCode.khr),
    );
    final khrDecoded = KhqrCodec.decode(khrRaw);
    expect(khrDecoded.isDynamic, isTrue);
    expect(khrDecoded.amount?.toDecimalString(), '50000.00');
    expect(khrDecoded.currency, CurrencyCode.khr);
  });

  test('Rejects corrupted checksum and malformed payloads', () {
    final valid = KhqrCodec.encode(
      accountNo: '333333333',
      currency: CurrencyCode.usd,
      merchantName: 'Dara Chan',
    );
    final lastChar = valid[valid.length - 1];
    final tampered =
        '${valid.substring(0, valid.length - 1)}${lastChar == '0' ? '1' : '0'}';

    expect(
      () => KhqrCodec.decode(tampered),
      throwsA(
        isA<KhqrParseFailure>().having(
          (f) => f.code,
          'code',
          KhqrParseErrorCode.invalidChecksum,
        ),
      ),
    );

    expect(
      () => KhqrCodec.decode('https://example.com/not-a-khqr'),
      throwsA(
        isA<KhqrParseFailure>().having(
          (f) => f.code,
          'code',
          KhqrParseErrorCode.invalidFormat,
        ),
      ),
    );
  });

  test('Rejects unsupported currency even with valid CRC', () {
    final valid = KhqrCodec.encode(
      accountNo: '333333333',
      currency: CurrencyCode.usd,
      merchantName: 'Test',
    );
    final withoutCrc =
        valid.substring(0, valid.length - 4).replaceFirst('5303840', '5303999');
    final crc = KhqrCodec.crc16Ccitt(utf8.encode(withoutCrc))
        .toRadixString(16)
        .toUpperCase()
        .padLeft(4, '0');

    expect(
      () => KhqrCodec.decode('$withoutCrc$crc'),
      throwsA(
        isA<KhqrParseFailure>().having(
          (f) => f.code,
          'code',
          KhqrParseErrorCode.unsupportedCurrency,
        ),
      ),
    );
  });

  test('Decodes partner MYBANK KHQR GUI (mybank@khqr) cleanly', () {
    final partnerQr = KhqrCodec.encode(
      accountNo: '444555666',
      currency: CurrencyCode.usd,
      merchantName: 'MYBANK Merchant',
      gui: 'mybank@khqr',
      amount: Money.parse('25.00', CurrencyCode.usd),
    );
    final decoded = KhqrCodec.decode(partnerQr);
    expect(decoded.gui, 'mybank@khqr');
    expect(decoded.resolvedBankCode, 'MYBANK');
    expect(decoded.isPartnerBankQr, isTrue);
    expect(decoded.accountNo, '444555666');
    expect(decoded.amount?.toDecimalString(), '25.00');
  });
}

