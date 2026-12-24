import 'package:expense_core/src/money.dart';

/// Why an expense or a payment cannot be counted in the balances of a group.
sealed class LedgerException implements Exception {
  const LedgerException();
}

/// An entry is not in the currency of its group.
final class MixedCurrenciesException extends LedgerException {
  /// Says that an entry in [found] is in a group that uses [expected].
  const MixedCurrenciesException({required this.expected, required this.found});

  /// The currency of the group.
  final String expected;

  /// The currency of the entry.
  final String found;

  @override
  String toString() =>
      'MixedCurrenciesException: expected $expected, found $found';
}

/// What people paid for an expense, or what they owe for it, is not its total.
final class UnbalancedExpenseException extends LedgerException {
  /// Says that [paid] was paid and [owed] is owed for an expense of [total].
  const UnbalancedExpenseException({
    required this.total,
    required this.paid,
    required this.owed,
  });

  /// The total of the expense.
  final Money total;

  /// The sum of what was paid.
  final Money paid;

  /// The sum of what is owed.
  final Money owed;

  @override
  String toString() =>
      'UnbalancedExpenseException: total $total, paid $paid, owed $owed';
}

/// What is wrong with a payment.
enum PaymentIssue {
  /// The amount is zero or negative.
  notPositive,

  /// Somebody would pay themselves.
  samePerson,
}

/// A payment that cannot be recorded.
final class InvalidPaymentException extends LedgerException {
  /// Says what is wrong with the payment.
  const InvalidPaymentException(this.issue);

  /// What is wrong.
  final PaymentIssue issue;

  @override
  String toString() => 'InvalidPaymentException: ${issue.name}';
}

/// What one expense or one payment changes in the balances of a group.
final class LedgerEntry {
  /// An expense of [total]: what each member paid and what each member owes, by member id.
  ///
  /// Throws an [UnbalancedExpenseException] when one of both does not add up to [total], a
  /// [MixedCurrenciesException] when an amount has another currency, and a [RangeError] when an
  /// amount is negative or a sum is beyond the limits of [Money].
  factory LedgerEntry.expense({
    required Money total,
    required Map<String, Money> paid,
    required Map<String, Money> owed,
  }) {
    final zero = Money(0, total.currency);
    Money sum(Iterable<Money> amounts, String name) =>
        amounts.fold(zero, (soFar, amount) {
          _checkCurrency(amount.currency, total.currency);
          RangeError.checkNotNegative(amount.amountMinor, name);
          return soFar + amount;
        });

    final paidSum = sum(paid.values, 'paid');
    final owedSum = sum(owed.values, 'owed');
    if (paidSum != total || owedSum != total) {
      throw UnbalancedExpenseException(
        total: total,
        paid: paidSum,
        owed: owedSum,
      );
    }
    final nets = {...paid};
    for (final MapEntry(key: member, value: share) in owed.entries) {
      nets[member] = (nets[member] ?? zero) - share;
    }
    return LedgerEntry._(total.currency, Map.unmodifiable(nets));
  }

  /// An expense of [total] as it counts for [memberId] alone: all others are one person, [others].
  /// That is enough for the balance of this one member.
  ///
  /// Without [paid] they did not pay, and without [owed] they have no share. Throws like
  /// [LedgerEntry.expense].
  factory LedgerEntry.expenseOfOne(
    String memberId, {
    required Money total,
    Money? paid,
    Money? owed,
  }) {
    Map<String, Money> withOthers(Money? amount) {
      final own = amount ?? Money(0, total.currency);
      return {memberId: own, others: total - own};
    }

    return LedgerEntry.expense(
      total: total,
      paid: withOthers(paid),
      owed: withOthers(owed),
    );
  }

  /// A payment of [amount] from one member to another.
  ///
  /// The undo of a payment is a payment of the same amount in the other direction.
  ///
  /// Throws an [InvalidPaymentException] when [amount] is not above zero or both members are the
  /// same.
  factory LedgerEntry.payment({
    required String fromMember,
    required String toMember,
    required Money amount,
  }) {
    if (amount.amountMinor <= 0) {
      throw const InvalidPaymentException(PaymentIssue.notPositive);
    }
    if (fromMember == toMember) {
      throw const InvalidPaymentException(PaymentIssue.samePerson);
    }
    return LedgerEntry._(
      amount.currency,
      Map.unmodifiable({
        fromMember: amount,
        toMember: Money(-amount.amountMinor, amount.currency),
      }),
    );
  }

  const LedgerEntry._(this.currency, this.nets);

  /// Stands for everybody else in [LedgerEntry.expenseOfOne]. It is no member id.
  static const others = 'others';

  /// The currency of all amounts of this entry.
  final String currency;

  /// What this entry adds to the balance of each member. It adds up to zero.
  final Map<String, Money> nets;
}

/// The balance of every member who appears in [entries], sorted by member id. It adds up to zero.
///
/// Above zero: the group owes this member. Below zero: this member owes the group.
///
/// Throws a [MixedCurrenciesException] when an entry is not in [currency], and a [RangeError] when
/// a balance is beyond the limits of [Money].
Map<String, Money> netBalances(
  Iterable<LedgerEntry> entries, {
  required String currency,
}) {
  // BigInt, because a sum may pass 2^53 on the way to a result that fits.
  final sums = <String, BigInt>{};
  for (final entry in entries) {
    _checkCurrency(entry.currency, currency);
    for (final MapEntry(key: member, value: net) in entry.nets.entries) {
      sums[member] =
          (sums[member] ?? BigInt.zero) + BigInt.from(net.amountMinor);
    }
  }
  return Map.unmodifiable({
    for (final member in sums.keys.toList()..sort())
      member: Money(sums[member]!.toInt(), currency),
  });
}

/// What [memberId] has to settle before leaving the group, or null when their balance is zero.
///
/// [nets] comes from [netBalances]. Above zero: the group still owes them. Below zero: they owe it.
///
/// A balance of zero does not mean that no debt names them. When Ana owes Ben, Ben owes Cem and Cem
/// owes Ana the same amount, all balances are zero, and a group with simplify off still shows the
/// three debts.
Money? openBalanceOf(String memberId, Map<String, Money> nets) {
  final net = nets[memberId];
  return net == null || net.amountMinor == 0 ? null : net;
}

/// Adds up [amounts] for each currency, sorted by currency code.
///
/// A currency that adds up to zero is left out, so an empty list means that all is settled. Throws a
/// [RangeError] when a sum is beyond the limits of [Money].
List<Money> sumPerCurrency(Iterable<Money> amounts) => List.unmodifiable([
  for (final (currency, sum) in _sumsOf(amounts)) Money(sum.toInt(), currency),
]);

/// A total over several groups, one amount for each currency like in [sumPerCurrency]. It is partial
/// when something is left out.
typedef GroupsTotal = ({List<Money> amounts, bool isPartial});

/// Adds up the [balances] of one person in several groups. Null stands for a group whose own balance
/// is not available.
///
/// It never fails, because one group must not take the total of the others away. Such a group is left
/// out, and so is a currency whose sum is beyond the limits of [Money].
GroupsTotal totalOfGroups(Iterable<Money?> balances) {
  final known = balances.nonNulls.toList();
  final sums = _sumsOf(known);
  final limit = BigInt.from(Money.maxAmountMinor);
  final amounts = [
    for (final (currency, sum) in sums)
      if (sum.abs() <= limit) Money(sum.toInt(), currency),
  ];
  return (
    amounts: List.unmodifiable(amounts),
    isPartial: known.length < balances.length || amounts.length < sums.length,
  );
}

/// The sums that are not zero, sorted by currency code. BigInt, because a sum may pass 2^53 on the
/// way to a result that fits.
List<(String, BigInt)> _sumsOf(Iterable<Money> amounts) {
  final sums = <String, BigInt>{};
  for (final Money(:amountMinor, :currency) in amounts) {
    sums[currency] = (sums[currency] ?? BigInt.zero) + BigInt.from(amountMinor);
  }
  return [
    for (final currency in sums.keys.toList()..sort())
      if (sums[currency] != BigInt.zero) (currency, sums[currency]!),
  ];
}

void _checkCurrency(String found, String expected) {
  if (found != expected) {
    throw MixedCurrenciesException(expected: expected, found: found);
  }
}
