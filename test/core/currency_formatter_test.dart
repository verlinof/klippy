import 'package:flutter_test/flutter_test.dart';
import 'package:klippy/core/utils/currency_formatter.dart';

void main() {
  group('CurrencyFormatter.formatIdr', () {
    test('formats zero and positive rupiah values with dot separators', () {
      expect(CurrencyFormatter.formatIdr(0), 'Rp 0');
      expect(CurrencyFormatter.formatIdr(500), 'Rp 500');
      expect(CurrencyFormatter.formatIdr(28000), 'Rp 28.000');
      expect(CurrencyFormatter.formatIdr(14820500), 'Rp 14.820.500');
    });

    test('formats sign prefixes when requested', () {
      expect(
        CurrencyFormatter.formatIdr(28000, showSign: true, isPositive: true),
        '+Rp 28.000',
      );
      expect(
        CurrencyFormatter.formatIdr(28000, showSign: true, isNegative: true),
        '-Rp 28.000',
      );
      expect(
        CurrencyFormatter.formatIdr(28000, isNegative: true),
        '-Rp 28.000',
      );
      expect(
        CurrencyFormatter.formatIdr(28000, showSign: true),
        '+Rp 28.000',
      );
      expect(
        CurrencyFormatter.formatIdr(0, showSign: true),
        'Rp 0',
      );
      expect(
        CurrencyFormatter.formatIdr(-15000),
        '-Rp 15.000',
      );
    });
  });

  group('CurrencyFormatter.formatCompactIdr', () {
    test('formats compact Indonesian rupiah units', () {
      expect(CurrencyFormatter.formatCompactIdr(0), 'Rp 0');
      expect(CurrencyFormatter.formatCompactIdr(950), 'Rp 950');
      expect(CurrencyFormatter.formatCompactIdr(620000), 'Rp 620 rb');
      expect(CurrencyFormatter.formatCompactIdr(1500), 'Rp 1,5 rb');
      expect(CurrencyFormatter.formatCompactIdr(9400000), 'Rp 9,4 jt');
      expect(CurrencyFormatter.formatCompactIdr(10000000), 'Rp 10 jt');
      expect(CurrencyFormatter.formatCompactIdr(1250000000), 'Rp 1,3 M');
      expect(CurrencyFormatter.formatCompactIdr(-2500000), '-Rp 2,5 jt');
    });
  });

  group('CurrencyFormatter.parseIdrInput', () {
    test('parses valid Indonesian and signed rupiah inputs', () {
      expect(CurrencyFormatter.parseIdrInput('50000'), 50000);
      expect(CurrencyFormatter.parseIdrInput('50.000'), 50000);
      expect(CurrencyFormatter.parseIdrInput('Rp 1.250.000'), 1250000);
      expect(CurrencyFormatter.parseIdrInput('Rp 1.250.000,00'), 1250000);
      expect(CurrencyFormatter.parseIdrInput('1,250,000.00'), 1250000);
      expect(CurrencyFormatter.parseIdrInput('  +145.000  '), 145000);
      expect(CurrencyFormatter.parseIdrInput('-28.000'), 28000);
      expect(CurrencyFormatter.parseIdrInput('28,000'), 28000);
    });

    test('returns null for invalid, empty, or zero input', () {
      expect(CurrencyFormatter.parseIdrInput(''), isNull);
      expect(CurrencyFormatter.parseIdrInput('   '), isNull);
      expect(CurrencyFormatter.parseIdrInput('0'), isNull);
      expect(CurrencyFormatter.parseIdrInput('Rp 0'), isNull);
      expect(CurrencyFormatter.parseIdrInput('Rp 0,00'), isNull);
      expect(CurrencyFormatter.parseIdrInput('abc'), isNull);
      expect(CurrencyFormatter.parseIdrInput('Rp -'), isNull);
    });
  });
}
