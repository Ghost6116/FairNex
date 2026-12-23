import 'package:expense_core/expense_core.dart';
import 'package:test/test.dart';

void main() {
  group('currencyExponents', () {
    test('has the 155 currencies that people pay with, sorted by code', () {
      final codes = currencyExponents.keys.toList();

      expect(codes, hasLength(155));
      expect(codes, everyElement(matches(RegExp(r'^[A-Z]{3}$'))));
      expect(codes, [...codes]..sort());
    });

    test('has two decimals except for these 23 currencies', () {
      List<String> withExponent(int exponent) => [
        for (final MapEntry(:key, :value) in currencyExponents.entries)
          if (value == exponent) key,
      ];

      expect(
        withExponent(0).join(' '),
        'BIF CLP DJF GNF ISK JPY KMF KRW PYG RWF UGX VND VUV XAF XOF XPF',
      );
      expect(withExponent(3).join(' '), 'BHD IQD JOD KWD LYD OMR TND');
      expect(withExponent(2), hasLength(155 - 16 - 7));
    });

    test('leaves out funds, metals, accounting units and test codes', () {
      const leftOut =
          'BOV CHE CHW CLF COU MXV USN UYI UYW XAD '
          'XAG XAU XBA XBB XBC XBD XDR XPD XPT XSU XTS XUA XXX';

      expect(
        currencyExponents.keys.toSet().intersection(leftOut.split(' ').toSet()),
        isEmpty,
      );
    });

    test('cannot be changed', () {
      expect(() => currencyExponents['EUR'] = 3, throwsUnsupportedError);
    });
  });

  group('currencyExponent', () {
    test('is the number of decimals', () {
      expect(currencyExponent('JPY'), 0);
      expect(currencyExponent('EUR'), 2);
      expect(currencyExponent('KWD'), 3);
    });

    test('throws for an unknown code instead of guessing', () {
      for (final code in ['XXX', 'eur', '']) {
        expect(() => currencyExponent(code), throwsArgumentError, reason: code);
      }
    });
  });

  group('currencySymbol', () {
    test('is the sign of the currency', () {
      expect(currencySymbol('EUR'), '€');
      expect(currencySymbol('INR'), '₹');
      expect(currencySymbol('USD'), r'$');
    });

    test('is the code when the currency has no sign of its own', () {
      expect(currencySymbol('CHF'), 'CHF');
      expect(currencySymbol('SEK'), 'SEK');
    });

    test('never stands for two currencies', () {
      final symbols = currencyExponents.keys.map(currencySymbol);

      expect(symbols.toSet(), hasLength(currencyExponents.length));
    });

    test('differs from the code for exactly 19 currencies', () {
      final withSign = [
        for (final code in currencyExponents.keys)
          if (currencySymbol(code) != code) code,
      ];

      expect(
        withSign.join(' '),
        'AUD BRL CAD CNY EUR GBP HKD ILS INR JPY KRW MXN NZD PHP THB TWD USD '
        'VND XCD',
      );
    });
  });
}
