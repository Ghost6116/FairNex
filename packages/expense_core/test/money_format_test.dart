import 'dart:math';

import 'package:expense_core/expense_core.dart';
import 'package:test/test.dart';

const en = MoneyLanguage.en;
const de = MoneyLanguage.de;

const minus = '\u2212';
const space = '\u00A0';

/// The result as short text, so that a table of cases stays readable.
String read(
  String text,
  String currency,
  MoneyLanguage language, {
  AmountRange range = AmountRange.aboveZero,
}) => switch (parseAmount(text, currency, language, range: range)) {
  ValidAmount(:final amount) => '${amount.amountMinor}',
  AmountEmpty() => 'empty',
  AmountNotANumber() => 'not a number',
  AmountTooManyDecimals(:final allowed) => 'more than $allowed decimals',
  AmountTooSmall(:final lowest) => 'below ${lowest.amountMinor}',
  AmountTooLarge(:final highest) => 'above ${highest.amountMinor}',
  AmountUnclear(:final asDecimals, :final asThousands) =>
    '${asDecimals.amountMinor} or ${asThousands.amountMinor}',
};

/// Random amounts of every length up to the highest entry.
int randomMinor(Random random) {
  final digits = 1 + random.nextInt(12);
  final any = random.nextInt(1000000) * 1000000 + random.nextInt(1000000);
  return any % pow(10, digits).toInt() + 1;
}

final currencies = currencyExponents.keys.toList();

void main() {
  test('a language is found by its code', () {
    expect(MoneyLanguage.values.byName('en'), en);
    expect(MoneyLanguage.values.byName('de'), de);
  });

  group('formatAmount', () {
    test('writes the amount the way of the language', () {
      const cases = [
        (0, 'EUR', '€0.00', '0,00_€'),
        (1, 'EUR', '€0.01', '0,01_€'),
        (99, 'EUR', '€0.99', '0,99_€'),
        (100, 'EUR', '€1.00', '1,00_€'),
        (9600, 'EUR', '€96.00', '96,00_€'),
        (99999, 'EUR', '€999.99', '999,99_€'),
        (123456, 'EUR', '€1,234.56', '1.234,56_€'),
        (maxEntryMinor, 'EUR', '€10,000,000,000.00', '10.000.000.000,00_€'),
        (0, 'JPY', '¥0', '0_¥'),
        (5, 'JPY', '¥5', '5_¥'),
        (1000, 'JPY', '¥1,000', '1.000_¥'),
        (123456, 'JPY', '¥123,456', '123.456_¥'),
        (0, 'KWD', 'KWD_0.000', '0,000_KWD'),
        (5, 'KWD', 'KWD_0.005', '0,005_KWD'),
        (1234, 'KWD', 'KWD_1.234', '1,234_KWD'),
        (1234567, 'KWD', 'KWD_1,234.567', '1.234,567_KWD'),
        (123450, 'CHF', 'CHF_1,234.50', '1.234,50_CHF'),
        (123450, 'CAD', r'CA$1,234.50', r'1.234,50_CA$'),
      ];

      for (final (minor, currency, english, german) in cases) {
        final money = Money(minor, currency);

        // The table shows the space that never breaks a line as _.
        expect(formatAmount(money, en).replaceAll(space, '_'), english);
        expect(formatAmount(money, de).replaceAll(space, '_'), german);
      }
    });

    test('writes the minus in front of everything', () {
      expect(formatAmount(Money(-500, 'EUR'), en), '$minus€5.00');
      expect(formatAmount(Money(-500, 'EUR'), de), '${minus}5,00$space€');
      expect(formatAmount(Money(-500, 'CHF'), en), '${minus}CHF${space}5.00');
      expect(formatAmount(Money(-123456, 'JPY'), en), '$minus¥123,456');
    });

    test('can write a plus, but never for zero', () {
      String format(int minor, MoneyLanguage language) => formatAmount(
        Money(minor, 'EUR'),
        language,
        sign: AmountSign.plusAndMinus,
      );

      expect(format(14820, en), '+€148.20');
      expect(format(14820, de), '+148,20$space€');
      expect(format(-14820, en), '$minus€148.20');
      expect(format(0, en), '€0.00');
    });

    test('can leave out the sign', () {
      for (final minor in [4620, -4620]) {
        expect(
          formatAmount(Money(minor, 'EUR'), en, sign: AmountSign.none),
          '€46.20',
        );
      }
    });

    test('is exact for the largest and smallest amount', () {
      expect(
        formatAmount(Money(Money.maxAmountMinor, 'EUR'), en),
        '€90,071,992,547,409.91',
      );
      expect(
        formatAmount(Money(Money.minAmountMinor, 'JPY'), de),
        '${minus}9.007.199.254.740.991$space¥',
      );
    });

    test('throws for an unknown currency', () {
      expect(() => formatAmount(Money(1, 'XXX'), en), throwsArgumentError);
    });

    test('groups 1,000 random amounts by three digits', () {
      final random = Random(20261223);

      for (var i = 0; i < 1000; i++) {
        final currency = currencies[random.nextInt(currencies.length)];
        final exponent = currencyExponent(currency);
        final money = Money(randomMinor(random), currency);
        final decimals = exponent == 0 ? '' : '\\.\\d{$exponent}';
        final text = formatAmount(money, en);
        final reason = 'case $i: $money is $text';

        expect(
          text,
          matches(
            RegExp(
              '^${RegExp.escape(currencySymbol(currency))}$space?'
              '(0|[1-9]\\d{0,2}(,\\d{3})*)$decimals\$',
            ),
          ),
          reason: reason,
        );
        expect(
          BigInt.parse(text.replaceAll(RegExp(r'\D'), '')),
          BigInt.from(money.amountMinor),
          reason: reason,
        );
        // German is the same number with the two signs swapped, and the currency behind it.
        final number = text.replaceAll(RegExp(r'[^\d.,]'), '');
        final swapped = number.replaceAllMapped(
          RegExp('[.,]'),
          (match) => match[0] == '.' ? ',' : '.',
        );
        expect(
          formatAmount(money, de),
          '$swapped$space${currencySymbol(currency)}',
          reason: reason,
        );
      }
    });
  });

  group('formatAmountForInput', () {
    test('has the decimal sign of the language and no groups', () {
      expect(formatAmountForInput(Money(123450, 'EUR'), en), '1234.50');
      expect(formatAmountForInput(Money(123450, 'EUR'), de), '1234,50');
      expect(formatAmountForInput(Money(1234, 'JPY'), de), '1234');
      expect(formatAmountForInput(Money(1234567, 'KWD'), de), '1234,567');
      expect(formatAmountForInput(Money(0, 'EUR'), en), '0.00');
    });

    test('has the minus of the keyboard', () {
      expect(formatAmountForInput(Money(-250, 'EUR'), en), '-2.50');
      expect(formatAmountForInput(Money(-250, 'JPY'), en), '-250');
    });
  });

  group('parseAmount', () {
    test('reads a comma and a point in both languages', () {
      for (final language in MoneyLanguage.values) {
        for (final (text, minor) in [
          ('12', 1200),
          ('12.5', 1250),
          ('12,5', 1250),
          ('12.50', 1250),
          ('12,50', 1250),
          ('.5', 50),
          (',5', 50),
          ('5.', 500),
          ('5,', 500),
          ('0.01', 1),
          ('007', 700),
          ('+5', 500),
          // 0.29 * 100 is 28.999999999999996 with a double.
          ('0.29', 29),
        ]) {
          expect(read(text, 'EUR', language), '$minor', reason: text);
        }
      }
    });

    test('reads groups in both languages when they are clear', () {
      for (final language in MoneyLanguage.values) {
        for (final text in [
          '1234567.50',
          '1,234,567.50',
          '1.234.567,50',
          '1 234 567,50',
          '1${space}234${space}567.50',
          '1\u202F234\u202F567,5',
          "1'234'567.50",
          '1’234’567.50',
          '12,34,567.50',
        ]) {
          expect(read(text, 'EUR', language), '123456750', reason: text);
        }
        expect(read('1.234.567', 'EUR', language), '123456700');
        expect(read('1,234,567', 'EUR', language), '123456700');
        expect(read('1,00,000', 'INR', language), '10000000');
        expect(read('1 234', 'KWD', language), '1234000');
        expect(read('1.234,567', 'KWD', language), '1234567');
        expect(read('1,234.567', 'KWD', language), '1234567');
      }
    });

    test('never guesses what one sign before three digits means', () {
      const cases = [
        ('JPY', '1,234', en, '1234'),
        ('JPY', '1.234', en, 'more than 0 decimals'),
        ('JPY', '1.234', de, '1234'),
        ('JPY', '1,234', de, 'more than 0 decimals'),
        ('EUR', '1,234', en, '123400'),
        ('EUR', '1.234', en, 'more than 2 decimals'),
        ('EUR', '1.234', de, '123400'),
        ('EUR', '1,234', de, 'more than 2 decimals'),
        ('KWD', '1,234', en, '1234 or 1234000'),
        ('KWD', '1.234', en, '1234'),
        ('KWD', '1.234', de, '1234 or 1234000'),
        ('KWD', '1,234', de, '1234'),
      ];

      for (final (currency, text, language, result) in cases) {
        expect(
          read(text, currency, language),
          result,
          reason: '$text $currency ${language.name}',
        );
      }
    });

    test('reads a sign as decimals where it cannot separate thousands', () {
      for (final language in MoneyLanguage.values) {
        for (final (text, minor) in [
          ('0,234', 234),
          ('0.234', 234),
          ('01,234', 1234),
          ('1234,567', 1234567),
          ('1234.567', 1234567),
          ('1,23', 1230),
          ('1.23', 1230),
        ]) {
          expect(read(text, 'KWD', language), '$minor', reason: text);
        }
        expect(read('0,234', 'EUR', language), 'more than 2 decimals');
        expect(read('1234.567', 'EUR', language), 'more than 2 decimals');
      }
    });

    test('ignores spaces around the text', () {
      expect(read(' 12.50\n', 'EUR', en), '1250');
      expect(read('$space 12,50$space', 'EUR', de), '1250');
    });

    test('ignores the sign or code of the currency of the field', () {
      for (final language in MoneyLanguage.values) {
        for (final text in [
          '€12.50',
          '€ 12,50',
          '12,50€',
          '12,50 €',
          'EUR 12.50',
          '12.50${space}EUR',
          '+€12.50',
          ' € 12,50 ',
        ]) {
          expect(read(text, 'EUR', language), '1250', reason: text);
        }
        expect(read('CHF 1’234.50', 'CHF', language), '123450');
        expect(read(r'5 CA$', 'CAD', language), '500');
        expect(
          read('$minus€5.00', 'EUR', language, range: AmountRange.signed),
          '-500',
        );
      }
    });

    test('never takes the sign of another currency for its own', () {
      // These end or start like the right one.
      expect(read(r'5 CA$', 'USD', en), 'not a number');
      expect(read(r'5 CA$', 'AUD', en), 'not a number');
      expect(read(r'$5', 'CAD', en), 'not a number');
      expect(read('CN¥5', 'JPY', en), 'not a number');
    });

    test('reads the dash that stands for no cents on a price', () {
      for (final language in MoneyLanguage.values) {
        for (final (text, currency, minor) in [
          ('5,-', 'EUR', 500),
          ('5,– €', 'EUR', 500),
          ('12.-', 'CHF', 1200),
          ('500/-', 'INR', 50000),
          ('₹1,50,000/-', 'INR', 15000000),
          // The sign before the dash starts the decimals, so the other one separates thousands.
          ('1.234,-', 'EUR', 123400),
          ('1.234,-', 'KWD', 1234000),
        ]) {
          expect(read(text, currency, language), '$minor', reason: text);
        }
      }
    });

    test('says when nothing was typed', () {
      for (final text in ['', ' ', '\t\n', space]) {
        expect(read(text, 'EUR', en), 'empty', reason: '"$text"');
      }
    });

    test('refuses what is not a number', () {
      const texts = [
        '.',
        ',',
        '-',
        '+',
        '--5',
        '+-5',
        '- 5',
        'abc',
        '12a',
        '1e3',
        '0x10',
        'NaN',
        r'$5',
        '5 USD',
        r'CA$5',
        '€',
        '€€5',
        '€5€',
        '€-5',
        '5€0',
        '5-',
        '5,--',
        '-,-',
        '/-',
        '٣',
        '12 50',
        '12 .50',
        '1..5',
        '1.2.3',
        '1.23.456',
        '1,2345,678',
        '1,234,56',
        '1.00.000',
        '0,234,567',
        '1,234.567.890',
        '1,234.567,89',
        '1 234.567,89',
        '1.234 567',
        '1,234 567',
        '1,00,000,5',
      ];

      for (final language in MoneyLanguage.values) {
        for (final text in texts) {
          expect(read(text, 'EUR', language), 'not a number', reason: text);
        }
      }
    });

    test('refuses too many decimals and never rounds', () {
      for (final language in MoneyLanguage.values) {
        expect(read('0.001', 'EUR', language), 'more than 2 decimals');
        expect(read('1.2345', 'KWD', language), 'more than 3 decimals');
        expect(read('1,5', 'JPY', language), 'more than 0 decimals');
        expect(read('1,234.500', 'EUR', language), 'more than 2 decimals');
      }
    });

    test('accepts zero and negative amounts only where they are allowed', () {
      String inRange(String text, AmountRange range) =>
          read(text, 'EUR', en, range: range);

      for (final zero in ['0', '0.00', '-0', '+0']) {
        expect(inRange(zero, AmountRange.aboveZero), 'below 1', reason: zero);
        expect(inRange(zero, AmountRange.zeroOrMore), '0', reason: zero);
        expect(inRange(zero, AmountRange.signed), '0', reason: zero);
      }
      for (final negative in ['-2.50', '${minus}2.50']) {
        expect(inRange(negative, AmountRange.aboveZero), 'below 1');
        expect(inRange(negative, AmountRange.zeroOrMore), 'below 0');
        expect(inRange(negative, AmountRange.signed), '-250');
      }
      expect(inRange('0.01', AmountRange.aboveZero), '1');
      expect(inRange('+2.50', AmountRange.signed), '250');
    });

    test('accepts up to 10^12 minor units, also in a browser', () {
      expect(read('10000000000', 'EUR', en), '$maxEntryMinor');
      expect(read('10,000,000,000.01', 'EUR', en), 'above $maxEntryMinor');
      expect(read('1.000.000.000.000', 'JPY', de), '$maxEntryMinor');
      expect(read('1.000.000.000.001', 'JPY', de), 'above $maxEntryMinor');
      expect(read('1000000000,001', 'KWD', de), 'above $maxEntryMinor');
      // Rounds to 2^53 as a browser number.
      expect(read('90071992547409.93', 'EUR', en), 'above $maxEntryMinor');
      expect(read('9' * 100000, 'EUR', en), 'above $maxEntryMinor');
      expect(read('${'0' * 100}5', 'EUR', en), '500');
      expect(
        read('-10000000000', 'EUR', en, range: AmountRange.signed),
        '-$maxEntryMinor',
      );
      expect(
        read('-10000000000.01', 'EUR', en, range: AmountRange.signed),
        'below -$maxEntryMinor',
      );
      expect(read('-${'9' * 100}', 'EUR', en), 'below 1');
    });

    test('says that an unclear negative amount is not allowed at all', () {
      expect(read('-1,234', 'KWD', en), 'below 1');
      expect(
        read('-1,234', 'KWD', en, range: AmountRange.signed),
        '-1234 or -1234000',
      );
    });

    test('throws for an unknown currency', () {
      expect(() => parseAmount('1', 'XXX', en), throwsArgumentError);
    });

    test('reads 1,000 random amounts back from a text field', () {
      final random = Random(20261224);

      for (var i = 0; i < 1000; i++) {
        final currency = currencies[random.nextInt(currencies.length)];
        final minor = randomMinor(random) * (random.nextBool() ? 1 : -1);
        final money = Money(minor, currency);

        for (final language in MoneyLanguage.values) {
          final text = formatAmountForInput(money, language);

          expect(
            read(text, currency, language, range: AmountRange.signed),
            '$minor',
            reason: 'case $i: $text $currency ${language.name}',
          );
        }
      }
    });

    test('reads 1,000 amounts that the app shows, when they are pasted', () {
      final random = Random(20261227);

      for (var i = 0; i < 1000; i++) {
        final currency = currencies[random.nextInt(currencies.length)];
        final minor = randomMinor(random) * (random.nextBool() ? 1 : -1);

        for (final language in MoneyLanguage.values) {
          final text = formatAmount(Money(minor, currency), language);

          expect(
            read(text, currency, language, range: AmountRange.signed),
            '$minor',
            reason: 'case $i: $text ${language.name}',
          );
        }
      }
    });

    test('reads 1,000 random amounts in either style right, or refuses', () {
      final random = Random(20261225);
      final results = <String, int>{};

      for (var i = 0; i < 1000; i++) {
        final currency = currencies[random.nextInt(currencies.length)];
        final minor = randomMinor(random);

        for (final style in MoneyLanguage.values) {
          final text = formatAmount(
            Money(minor, currency),
            style,
          ).replaceAll(RegExp(r'[^\d.,]'), '');

          for (final language in MoneyLanguage.values) {
            final parsed = parseAmount(text, currency, language);
            final reason = 'case $i: $text $currency ${language.name}';

            if (parsed case ValidAmount(:final amount)) {
              expect(amount, Money(minor, currency), reason: reason);
            } else {
              // Only the other language can be in doubt.
              expect(language, isNot(style), reason: reason);
              expect(
                parsed,
                anyOf(isA<AmountTooManyDecimals>(), isA<AmountUnclear>()),
                reason: reason,
              );
            }
            final name = parsed is ValidAmount ? 'read' : 'refused';
            results[name] = (results[name] ?? 0) + 1;
          }
        }
      }
      // Both must really have happened.
      expect(results['read'], greaterThan(3000));
      expect(results['refused'], greaterThan(10));
    });
  });

  test('gives the same texts on a phone and in a browser', () {
    final random = Random(20261226);
    var checksum = 0;

    for (var i = 0; i < 1000; i++) {
      final currency = currencies[random.nextInt(currencies.length)];
      final money = Money(
        randomMinor(random) * (random.nextBool() ? 1 : -1),
        currency,
      );
      final typed =
          '${random.nextInt(2000)}${random.nextBool() ? '.' : ','}'
          '${random.nextInt(2000)}';
      final line = [
        for (final language in MoneyLanguage.values) ...[
          formatAmount(money, language),
          formatAmountForInput(money, language),
          read(typed, currency, language),
        ],
      ].join('|');

      for (final unit in line.codeUnits) {
        checksum = (checksum * 31 + unit) % 1000000007;
      }
    }

    // Written down once from the Dart VM. `dart test -p node` must get the same number.
    expect(checksum, 880120833);
  });
}
