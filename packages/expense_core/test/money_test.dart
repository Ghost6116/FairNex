import 'dart:math';

import 'package:expense_core/expense_core.dart';
import 'package:test/test.dart';

void main() {
  group('Money', () {
    test('keeps the minor units and the currency', () {
      final money = Money(1234, 'EUR');

      expect(money.amountMinor, 1234);
      expect(money.currency, 'EUR');
    });

    test('can be zero or negative', () {
      expect(Money(0, 'EUR').amountMinor, 0);
      expect(Money(-1, 'EUR').amountMinor, -1);
    });

    test('has only one zero', () {
      // Negating 0 gives -0.0 in a browser. Parsed, so the compiler cannot work it out in advance.
      final zero = int.parse('0');

      expect(Money(-zero, 'EUR').amountMinor.isNegative, isFalse);
      expect(Money(-zero, 'EUR').toString(), 'Money(0, EUR)');
    });

    test('rejects anything but three capital letters', () {
      const codes = [
        '',
        'EU',
        'EURO',
        'eur',
        'Eur',
        'E1R',
        ' EUR',
        'EUR\n',
        'ÄÖÜ',
        // The characters right before A and right after Z.
        '@UR',
        'EU[',
      ];

      for (final code in codes) {
        expect(() => Money(1, code), throwsArgumentError, reason: '"$code"');
      }
    });

    test('accepts the largest and smallest amount, and nothing beyond', () {
      const max = Money.maxAmountMinor;
      const min = Money.minAmountMinor;

      expect(Money(max, 'EUR').amountMinor, max);
      expect(Money(min, 'EUR').amountMinor, min);
      expect(() => Money(max + 1, 'EUR'), throwsRangeError);
      expect(() => Money(min - 1, 'EUR'), throwsRangeError);
    });
  });

  group('adding and subtracting', () {
    test('is exact', () {
      expect(Money(1050, 'EUR') + Money(250, 'EUR'), Money(1300, 'EUR'));
      expect(Money(1050, 'EUR') - Money(250, 'EUR'), Money(800, 'EUR'));
    });

    test('goes below zero', () {
      expect(Money(100, 'EUR') - Money(250, 'EUR'), Money(-150, 'EUR'));
    });

    test('has no 0.1 + 0.2 problem', () {
      expect(Money(10, 'EUR') + Money(20, 'EUR'), Money(30, 'EUR'));
    });

    test('works for very large amounts', () {
      const trillion = 1000000000000;

      expect(
        Money(trillion, 'JPY') + Money(1, 'JPY'),
        Money(trillion + 1, 'JPY'),
      );
    });

    test('rejects different currencies', () {
      expect(() => Money(1, 'EUR') + Money(1, 'USD'), throwsArgumentError);
      expect(() => Money(1, 'EUR') - Money(1, 'USD'), throwsArgumentError);
    });

    test('rejects a result that is too large instead of rounding it', () {
      final max = Money(Money.maxAmountMinor, 'EUR');
      final min = Money(Money.minAmountMinor, 'EUR');

      expect(() => max + Money(1, 'EUR'), throwsRangeError);
      expect(() => max + max, throwsRangeError);
      expect(() => min - Money(1, 'EUR'), throwsRangeError);
      expect(() => min - max, throwsRangeError);
    });

    test('leaves the original amounts unchanged', () {
      final a = Money(100, 'EUR');
      final b = Money(30, 'EUR');

      expect(a + b, Money(130, 'EUR'));
      expect(a - b, Money(70, 'EUR'));
      expect(a, Money(100, 'EUR'));
      expect(b, Money(30, 'EUR'));
    });

    test('follows the rules of arithmetic for 1,000 random cases', () {
      final random = Random(
        20261222,
      ); // fixed seed: the same cases on every run
      const currencies = ['EUR', 'JPY', 'KWD', 'INR'];

      for (var i = 0; i < 1000; i++) {
        final currency = currencies[random.nextInt(currencies.length)];
        Money next() =>
            Money(random.nextInt(2000000001) - 1000000000, currency);
        final a = next();
        final b = next();
        final c = next();
        final zero = Money(0, currency);
        final reason = 'case $i: $a, $b, $c';

        expect(a + b, b + a, reason: reason);
        expect((a + b) + c, a + (b + c), reason: reason);
        expect((a + b) - b, a, reason: reason);
        expect(a + zero, a, reason: reason);
        expect(a - a, zero, reason: reason);
        expect(
          (a - b).amountMinor,
          a.amountMinor - b.amountMinor,
          reason: reason,
        );
      }
    });
  });

  group('equality', () {
    test('needs the same amount and the same currency', () {
      expect(Money(100, 'EUR'), Money(100, 'EUR'));
      expect(Money(100, 'EUR'), isNot(Money(101, 'EUR')));
      expect(Money(100, 'EUR'), isNot(Money(100, 'USD')));
      expect(Money(100, 'EUR'), isNot(100));
    });

    test('equal amounts have the same hash code', () {
      expect(Money(100, 'EUR').hashCode, Money(100, 'EUR').hashCode);
      expect({Money(100, 'EUR'), Money(100, 'EUR')}, hasLength(1));
    });
  });

  test('toString shows minor units and the code', () {
    expect(Money(-1234, 'EUR').toString(), 'Money(-1234, EUR)');
  });
}
