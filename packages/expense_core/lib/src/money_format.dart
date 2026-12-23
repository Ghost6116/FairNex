import 'package:expense_core/src/currency.dart';
import 'package:expense_core/src/money.dart';

/// A language that amounts are typed and shown in.
///
/// The names are language codes, so an app finds its language with
/// `MoneyLanguage.values.byName('de')`.
enum MoneyLanguage {
  /// English: `€1,234.50`.
  en(decimalSign: '.', groupSign: ','),

  /// German: `1.234,50 €`.
  de(decimalSign: ',', groupSign: '.');

  const MoneyLanguage({required this.decimalSign, required this.groupSign});

  /// The sign before the decimals.
  final String decimalSign;

  /// The sign between groups of three digits.
  final String groupSign;
}

/// Which sign [formatAmount] writes.
enum AmountSign {
  /// A minus for negative amounts.
  minus,

  /// A minus for negative amounts and a plus for positive ones. Zero has no sign.
  plusAndMinus,

  /// None, for an amount next to a text that says who owes whom: "you owe €46.20".
  none,
}

/// Shows [money] with its currency: `€1,234.50` in English, `1.234,50 €` in German.
///
/// A currency without a sign of its own shows its code: `CHF 1,234.50` and `1.234,50 CHF`. The minus
/// is the real minus sign (U+2212) and not a hyphen, because screen readers often skip a hyphen, and a
/// debt would then sound like a credit.
///
/// Keep the text on one line (`softWrap: false`). The space never breaks a line, but `−€46.20` can
/// break after the minus, and the next line then looks like a credit.
///
/// Throws an [ArgumentError] when the currency is not in [currencyExponents].
String formatAmount(
  Money money,
  MoneyLanguage language, {
  AmountSign sign = AmountSign.minus,
}) {
  final (:whole, :decimals) = _digits(money);
  final grouped = whole.replaceAllMapped(
    _groupEnd,
    (match) => '${match[0]}${language.groupSign}',
  );
  final number = decimals.isEmpty
      ? grouped
      : '$grouped${language.decimalSign}$decimals';
  final symbol = currencySymbol(money.currency);
  final signText = switch (sign) {
    AmountSign.minus ||
    AmountSign.plusAndMinus when money.amountMinor < 0 => _minus,
    AmountSign.plusAndMinus when money.amountMinor > 0 => '+',
    _ => '',
  };
  return switch (language) {
    MoneyLanguage.en when symbol == money.currency =>
      '$signText$symbol$_noBreakSpace$number',
    MoneyLanguage.en => '$signText$symbol$number',
    MoneyLanguage.de => '$signText$number$_noBreakSpace$symbol',
  };
}

/// Shows [money] as the content of a text field: `1234.50` in English, `1234,50` in German.
///
/// It has no currency and no groups. With groups, deleting digits from `1,234.50` would pass through
/// `1,23`, which means 1.23. [parseAmount] reads every such text back as the same amount.
///
/// Throws an [ArgumentError] when the currency is not in [currencyExponents].
String formatAmountForInput(Money money, MoneyLanguage language) {
  final (:whole, :decimals) = _digits(money);
  // A hyphen here: it is the minus that keyboards have.
  final sign = money.amountMinor < 0 ? '-' : '';
  return decimals.isEmpty
      ? '$sign$whole'
      : '$sign$whole${language.decimalSign}$decimals';
}

/// The amounts that [parseAmount] accepts. None may be larger than [maxEntryMinor].
enum AmountRange {
  /// For an expense, a payment or an item of a receipt.
  aboveZero(1),

  /// For the part that one person paid or owes.
  zeroOrMore(0),

  /// For an adjustment, which can also be negative.
  signed(-maxEntryMinor);

  const AmountRange(this.lowestMinor);

  /// The smallest amount, in minor units.
  final int lowestMinor;
}

/// What [parseAmount] made of a text: a [ValidAmount] or an [AmountProblem].
sealed class ParsedAmount {
  const ParsedAmount();
}

/// The text is an amount.
final class ValidAmount extends ParsedAmount {
  /// Creates the result for [amount].
  const ValidAmount(this.amount);

  /// The amount that was typed.
  final Money amount;
}

/// The text cannot be used as an amount. Each subclass is one reason.
sealed class AmountProblem extends ParsedAmount {
  const AmountProblem();
}

/// Nothing was typed.
final class AmountEmpty extends AmountProblem {
  /// Creates the problem.
  const AmountEmpty();
}

/// The text is not a number, or its signs are in impossible places, as in `12 50` or `1.2.3`.
final class AmountNotANumber extends AmountProblem {
  /// Creates the problem.
  const AmountNotANumber();
}

/// The number has more decimals than the currency. It is never rounded.
final class AmountTooManyDecimals extends AmountProblem {
  /// Creates the problem for a currency with [allowed] decimals.
  const AmountTooManyDecimals(this.allowed);

  /// The number of decimals of the currency, 0 for example for the yen.
  final int allowed;
}

/// The amount is zero or negative where that is not allowed, or below the lowest adjustment.
final class AmountTooSmall extends AmountProblem {
  /// Creates the problem for a range that starts at [lowest].
  const AmountTooSmall(this.lowest);

  /// The smallest amount that is allowed.
  final Money lowest;
}

/// The amount is above the highest one for an entry.
final class AmountTooLarge extends AmountProblem {
  /// Creates the problem for a range that ends at [highest].
  const AmountTooLarge(this.highest);

  /// The largest amount that is allowed.
  final Money highest;
}

/// The text has two meanings, one 1,000 times the other, so the person has to choose.
///
/// This happens only in currencies with three decimals: `1,234` in English can be 1.234 or 1,234.000
/// Kuwaiti dinars.
final class AmountUnclear extends AmountProblem {
  /// Creates the problem with both meanings.
  const AmountUnclear({required this.asDecimals, required this.asThousands});

  /// The amount when the sign starts the decimals. This is the smaller one.
  final Money asDecimals;

  /// The amount when the sign separates the thousands.
  final Money asThousands;
}

/// Reads an amount that a person typed or pasted in a field for [currency].
///
/// Phones show the decimal sign of their region and not of the app, so a comma and a point both work
/// in every language. The rules:
///
/// 1. Two different signs, `1.234,50` or `1,234.50`: the last one starts the decimals.
/// 2. The same sign several times, `1.234.567`: it separates groups of three digits. Indian groups
///    are fine as well: `1,00,000`.
/// 3. One sign: it starts the decimals, as in `12.5` or `12,5`. The only exception is the group sign
///    of [language] when it could really separate thousands, as in `1,234` in English: one to three
///    digits before it, no zero in front, and exactly three digits after it. Then it separates
///    thousands, except when the currency has three decimals. There both meanings are possible, and
///    the answer is [AmountUnclear].
/// 4. A space or an apostrophe can only separate groups.
/// 5. The sign or code of [currency] before or after the number is ignored, so that people can paste
///    what [formatAmount] wrote. The sign of another currency is refused.
/// 6. A dash can stand for "no cents", as on a price: `5,-`, `5.–` or `500/-`.
///
/// So the text is never read as 1,000 times more than it can also mean in this currency.
///
/// Throws an [ArgumentError] when [currency] is not in [currencyExponents]. Everything a person can
/// do wrong is an [AmountProblem].
ParsedAmount parseAmount(
  String text,
  String currency,
  MoneyLanguage language, {
  AmountRange range = AmountRange.aboveZero,
}) {
  final exponent = currencyExponent(currency);
  final typed = text.trim();
  if (typed.isEmpty) return const AmountEmpty();

  final isNegative = typed.startsWith('-') || typed.startsWith(_minus);
  final unsigned = isNegative || typed.startsWith('+')
      ? typed.substring(1)
      : typed;
  final number = _withoutCurrency(
    unsigned,
    currency,
  ).replaceFirstMapped(_noCents, (match) => match[1] ?? '');

  ParsedAmount read(String whole, String decimals) {
    if (decimals.length > exponent) return AmountTooManyDecimals(exponent);
    final digits = '$whole${decimals.padRight(exponent, '0')}'.replaceFirst(
      _leadingZeros,
      '',
    );
    // A browser reads up to 15 digits exactly. More are above every limit anyway.
    final size = digits.length > 15 ? maxEntryMinor + 1 : int.parse('0$digits');
    final minor = isNegative ? -size : size;
    if (minor < range.lowestMinor) {
      return AmountTooSmall(Money(range.lowestMinor, currency));
    }
    if (minor > maxEntryMinor) {
      return AmountTooLarge(Money(maxEntryMinor, currency));
    }
    return ValidAmount(Money(minor, currency));
  }

  final plain = _plainNumber.firstMatch(number);
  final asDecimals = plain == null ? null : read(plain[1]!, plain[2] ?? '');

  final groups =
      _groupedNumber.firstMatch(number) ?? _indianNumber.firstMatch(number);
  final asThousands = groups == null
      ? null
      : read(
          groups.namedGroup('whole')!.replaceAll(_notADigit, ''),
          groups.namedGroup('decimals') ?? '',
        );

  if (asThousands == null) return asDecimals ?? const AmountNotANumber();
  if (asDecimals == null) return asThousands;
  // Both readings fit, so the text has one sign, a comma or a point, with three digits after it.
  if (number.contains(language.decimalSign)) return asDecimals;
  if ((asDecimals, asThousands) case (
    ValidAmount(amount: final smaller),
    ValidAmount(amount: final larger),
  )) {
    return AmountUnclear(asDecimals: smaller, asThousands: larger);
  }
  return asThousands;
}

/// [text] without the sign or code of [currency] at its start or end.
String _withoutCurrency(String text, String currency) {
  for (final name in [currencySymbol(currency), currency]) {
    if (text.startsWith(name)) return text.substring(name.length).trimLeft();
    if (text.endsWith(name)) {
      return text.substring(0, text.length - name.length).trimRight();
    }
  }
  return text;
}

const _minus = '\u2212';
const _noBreakSpace = '\u00A0';

// The end of a group: a digit that is followed by one or more groups of three.
final _groupEnd = RegExp(r'\d(?=(?:\d{3})+$)');

// 5,- / 5.– / 500/-: the comma or point stays, because it still says which sign starts the decimals.
final _noCents = RegExp(r'(?:([.,])|/)[-–]$');

final _leadingZeros = RegExp('^0+');
final _notADigit = RegExp(r'\D');

// 1234 / 12.5 / 12,5 / 12. / .5
final _plainNumber = RegExp(r'^(?=[.,]?\d)(\d*)(?:[.,](\d*))?$');

// 1,234 / 1.234.567 / 1 234 567,50 / 1’234.50: one kind of sign between the groups, another one
// before the decimals.
final _groupedNumber = RegExp(
  r"^(?<whole>[1-9]\d{0,2}(?<sign>[.,\s'’])\d{3}(?:\k<sign>\d{3})*)"
  r'(?:(?!\k<sign>)[.,](?<decimals>\d*))?$',
);

// 1,00,000.50: in India only the last group has three digits.
final _indianNumber = RegExp(
  r'^(?<whole>[1-9]\d?(?:,\d{2})+,\d{3})(?:\.(?<decimals>\d*))?$',
);

/// The digits of [money] without its sign, cut before the decimals: `1234` and `50`.
({String whole, String decimals}) _digits(Money money) {
  final exponent = currencyExponent(money.currency);
  final digits = money.amountMinor.abs().toString().padLeft(exponent + 1, '0');
  final cut = digits.length - exponent;
  return (whole: digits.substring(0, cut), decimals: digits.substring(cut));
}
