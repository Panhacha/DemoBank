import 'package:demo_bank_app/core/utils/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money', () {
    test('parses and formats USD and KHR without floating-point drift', () {
      final usd = Money.parse('1000.00', CurrencyCode.usd);
      final khr = Money.parse('4000000', CurrencyCode.khr);

      expect(usd.minorUnits, BigInt.from(100000));
      expect(usd.toDecimalString(), '1000.00');
      expect(usd.format(), r'$1,000.00');

      expect(khr.minorUnits, BigInt.from(400000000));
      expect(khr.toDecimalString(), '4000000.00');
      expect(khr.format(), '4,000,000 ៛');
    });

    test('adds and subtracts exact minor units', () {
      final a = Money.parse('0.10', CurrencyCode.usd);
      final b = Money.parse('0.20', CurrencyCode.usd);
      final sum = a + b;

      expect(sum.toDecimalString(), '0.30');
    });

    test('rejects currency mismatch', () {
      final usd = Money.parse('10.00', CurrencyCode.usd);
      final khr = Money.parse('10000.00', CurrencyCode.khr);

      expect(() => usd + khr, throwsArgumentError);
    });
  });
}

