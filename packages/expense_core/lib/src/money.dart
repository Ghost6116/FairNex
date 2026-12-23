/// The highest amount of one expense or payment, in minor units: 10 billion euros.
///
/// It is far below [Money.maxAmountMinor], so that a balance over thousands of entries still fits
/// into [Money]. `parseAmount`, `computeSplit` and `checkPayers` refuse more, and the database has the
/// same limit. `LedgerEntry` does not check it, because it reads what is already saved.
const int maxEntryMinor = 1000000000000;

/// An exact amount of money: integer minor units (cents, paise) plus an ISO 4217 code.
///
/// Amounts are never `double`. The number of decimals of a currency is not stored here, so
/// `Money(1000, 'JPY')` is 1000 yen and `Money(1000, 'EUR')` is 10 euros.
final class Money {
  /// Creates an amount of [amountMinor] minor units in [currency].
  ///
  /// Throws an [ArgumentError] when [currency] is not three capital letters, and a [RangeError] when
  /// [amountMinor] is outside [minAmountMinor] to [maxAmountMinor].
  Money(int amountMinor, this.currency)
    // Browsers have a second zero, -0.0, which sorts below 0. Keep only the normal one.
    : amountMinor = amountMinor == 0 ? 0 : amountMinor {
    if (!_isCurrencyCode(currency)) {
      throw ArgumentError.value(
        currency,
        'currency',
        'must be three capital letters (ISO 4217)',
      );
    }
    RangeError.checkValueInInterval(
      amountMinor,
      minAmountMinor,
      maxAmountMinor,
      'amountMinor',
    );
  }

  /// The largest amount, 2^53 - 1.
  ///
  /// On the web a Dart `int` is a JavaScript number, which is exact only up to here. Phones use the
  /// same limit, so a phone and a browser can never disagree.
  static const int maxAmountMinor = 9007199254740991;

  /// The smallest amount, the negative of [maxAmountMinor].
  static const int minAmountMinor = -maxAmountMinor;

  /// The amount in minor units. It can be negative or zero.
  final int amountMinor;

  /// The ISO 4217 currency code, for example `EUR`.
  final String currency;

  /// Adds [other]. Throws an [ArgumentError] when the currencies differ.
  Money operator +(Money other) {
    _requireSameCurrency(other);
    return Money(amountMinor + other.amountMinor, currency);
  }

  /// Subtracts [other]. Throws an [ArgumentError] when the currencies differ.
  Money operator -(Money other) {
    _requireSameCurrency(other);
    return Money(amountMinor - other.amountMinor, currency);
  }

  @override
  bool operator ==(Object other) =>
      other is Money &&
      other.amountMinor == amountMinor &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(amountMinor, currency);

  /// For logs and test output only. Text for users comes from `formatAmount`.
  @override
  String toString() => 'Money($amountMinor, $currency)';

  // A regular expression is several times slower, and the balances of a large group need 100,000
  // amounts.
  static bool _isCurrencyCode(String text) =>
      text.length == 3 &&
      text.codeUnits.every((unit) => unit >= 0x41 && unit <= 0x5A);

  void _requireSameCurrency(Money other) {
    if (other.currency != currency) {
      throw ArgumentError.value(
        other.currency,
        'other',
        'cannot be combined with $currency',
      );
    }
  }
}
