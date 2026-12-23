import 'dart:math';

import 'package:expense_core/src/allocate.dart';
import 'package:expense_core/src/balances.dart';
import 'package:expense_core/src/money.dart';

/// One member owes another member an amount above zero.
final class Debt {
  /// Says that [debtor] owes [creditor] the [amount].
  const Debt({
    required this.debtor,
    required this.creditor,
    required this.amount,
  });

  /// The member id of the person who owes.
  final String debtor;

  /// The member id of the person who gets the money.
  final String creditor;

  /// How much is owed.
  final Money amount;

  @override
  bool operator ==(Object other) =>
      other is Debt &&
      other.debtor == debtor &&
      other.creditor == creditor &&
      other.amount == amount;

  @override
  int get hashCode => Object.hash(debtor, creditor, amount);

  @override
  String toString() => 'Debt($debtor owes $creditor $amount)';
}

/// The debts that a group shows: [simplifiedDebts] when [simplify] is on, else [pairwiseDebts].
List<Debt> groupDebts(
  Iterable<LedgerEntry> entries, {
  required String currency,
  required bool simplify,
}) => simplify
    ? simplifiedDebts(netBalances(entries, currency: currency))
    : pairwiseDebts(entries, currency: currency);

/// Who owes whom, from who paid for whom, sorted by debtor and then creditor.
///
/// The debts of a member always add up to their balance in [netBalances]. A pair has one debt at
/// most. A payment changes only the debt between its two members.
///
/// Throws a [MixedCurrenciesException] when an entry is not in [currency], and a [RangeError] when
/// a debt is beyond the limits of [Money].
List<Debt> pairwiseDebts(
  Iterable<LedgerEntry> entries, {
  required String currency,
}) {
  // By debtor, then creditor. Both directions of a pair are netted at the end.
  final owed = <String, Map<String, BigInt>>{};
  for (final entry in entries) {
    if (entry.currency != currency) {
      throw MixedCurrenciesException(expected: currency, found: entry.currency);
    }
    int net(String member) => entry.nets[member]!.amountMinor;
    final members = entry.nets.keys.toList()..sort();
    final creditors = [
      for (final member in members)
        if (net(member) > 0) member,
    ];
    final credits = [for (final creditor in creditors) net(creditor)];
    for (final debtor in members.where((member) => net(member) < 0)) {
      final parts = allocate(-net(debtor), [
        for (final credit in credits) BigInt.from(credit),
      ]);
      final debts = owed[debtor] ??= {};
      for (final (i, creditor) in creditors.indexed) {
        // The next debtor pays what is still open, so every payer ends at exactly zero.
        credits[i] -= parts[i];
        debts[creditor] =
            (debts[creditor] ?? BigInt.zero) + BigInt.from(parts[i]);
      }
    }
  }
  return _sorted([
    for (final MapEntry(key: debtor, value: debts) in owed.entries)
      for (final MapEntry(key: creditor, value: amount) in debts.entries)
        if (amount - (owed[creditor]?[debtor] ?? BigInt.zero) case final open
            when open > BigInt.zero)
          Debt(
            debtor: debtor,
            creditor: creditor,
            amount: Money(open.toInt(), currency),
          ),
  ]);
}

/// A short list of payments that settles [nets], sorted by debtor and then creditor.
///
/// The largest debtor pays the largest creditor until all are at zero; ties go by member id. That
/// takes at most one payment less than there are members.
///
/// [nets] comes from [netBalances]. Throws a [MixedCurrenciesException] when it has more than one
/// currency, and an [ArgumentError] when it does not add up to zero.
List<Debt> simplifiedDebts(Map<String, Money> nets) {
  if (nets.isEmpty) return const [];
  final currency = nets.values.first.currency;
  final open = <String, int>{};
  var sum = BigInt.zero;
  for (final member in nets.keys.toList()..sort()) {
    final net = nets[member]!;
    if (net.currency != currency) {
      throw MixedCurrenciesException(expected: currency, found: net.currency);
    }
    open[member] = net.amountMinor;
    sum += BigInt.from(net.amountMinor);
  }
  if (sum != BigInt.zero) {
    throw ArgumentError.value(nets, 'nets', 'must add up to zero');
  }

  final debts = <Debt>[];
  while (true) {
    // Members are sorted, and only a larger amount replaces the first one: ties go by member id.
    var debtor = open.keys.first;
    var creditor = debtor;
    for (final MapEntry(key: member, value: net) in open.entries) {
      if (net < open[debtor]!) debtor = member;
      if (net > open[creditor]!) creditor = member;
    }
    final amount = min(-open[debtor]!, open[creditor]!);
    if (amount == 0) return _sorted(debts);
    open[debtor] = open[debtor]! + amount;
    open[creditor] = open[creditor]! - amount;
    debts.add(
      Debt(debtor: debtor, creditor: creditor, amount: Money(amount, currency)),
    );
  }
}

/// A group that two people share: the debts it shows, and the member ids that they have in it.
typedef SharedGroup = ({List<Debt> debts, String me, String friend});

/// The balance between me and a friend over all [groups], one amount for each currency.
///
/// Above zero: the friend owes me. Below zero: I owe the friend. Empty: we are settled up. For the
/// part of one group, pass only that group.
List<Money> friendBalance(Iterable<SharedGroup> groups) => sumPerCurrency([
  for (final (:debts, :me, :friend) in groups)
    for (final Debt(:debtor, :creditor, :amount) in debts)
      if (debtor == friend && creditor == me)
        amount
      else if (debtor == me && creditor == friend)
        Money(-amount.amountMinor, amount.currency),
]);

List<Debt> _sorted(List<Debt> debts) => List.unmodifiable(
  debts..sort((a, b) {
    final byDebtor = a.debtor.compareTo(b.debtor);
    return byDebtor != 0 ? byDebtor : a.creditor.compareTo(b.creditor);
  }),
);
