import 'dart:math';

import 'package:expense_core/expense_core.dart';
import 'package:test/test.dart';

/// 1,000 random expenses for each method. The seed is fixed, so every run has the same ones.
void main() {
  for (final method in SplitMethod.values) {
    test('${method.name}: 1,000 random expenses', () {
      final random = Random(20261223 + method.index);
      for (var i = 0; i < 1000; i++) {
        final expense = _randomExpense(random, method);
        final reason = '$method, case $i: ${expense.total}';

        final shares = _split(expense.id, expense.total, expense.input);

        // Everyone who takes part has one share, sorted, and nobody owes less than nothing.
        final members = shares.map((share) => share.memberId).toList();
        expect(members, expense.ideals.keys.toList()..sort(), reason: reason);
        expect(shares.every((s) => s.owed.amountMinor >= 0), isTrue);

        final sum = shares.fold(
          BigInt.zero,
          (sum, share) => sum + BigInt.from(share.owed.amountMinor),
        );
        expect(sum, BigInt.from(expense.total.amountMinor), reason: reason);

        for (final share in shares) {
          // |owed - top / bottom| < 1, without a division.
          final (top, bottom) = expense.ideals[share.memberId]!;
          final off = BigInt.from(share.owed.amountMinor) * bottom - top;
          expect(
            off.abs() < bottom,
            isTrue,
            reason: '$reason, ${share.memberId}',
          );
        }

        // The order in which people were added does not matter.
        final other = _split(expense.id, expense.total, expense.shuffled);
        expect(_rows(other), _rows(shares), reason: reason);

        // Opening the saved expense and saving it again changes nothing.
        final reopened = SplitInput.fromStored(
          method: expense.input.method,
          shares: shares.reversed,
          items: switch (expense.input) {
            ItemizedSplit(:final items) => items,
            _ => const [],
          },
        );
        expect(reopened.method, method);
        expect(
          _rows(_split(expense.id, expense.total, reopened)),
          _rows(shares),
          reason: reason,
        );
      }
    });
  }

  test('adjustment: accepted exactly when no exact share is below zero', () {
    final random = Random(20261222);
    var accepted = 0;
    for (var i = 0; i < 1000; i++) {
      final count = 2 + random.nextInt(4);
      final total = 1 + random.nextInt(50);
      final typed = {
        for (var n = 0; n < count; n++) 'member-$n': random.nextInt(41) - 25,
      };
      final rest = total - typed.values.reduce((a, b) => a + b);
      // The exact share is rest / count + adjustment. Both sides are multiplied by count here.
      final isPossible =
          rest >= 0 && typed.values.every((value) => rest + value * count >= 0);

      // Every id gives the leftover cents to somebody else, and none may change the answer.
      for (var id = 0; id < 5; id++) {
        final result = computeSplit(
          expenseId: 'expense-$id',
          total: _eur(total),
          input: AdjustmentSplit(_euros(typed)),
        );
        expect(
          result,
          isPossible ? isA<ValidSplit>() : isA<SplitProblem>(),
          reason: 'case $i, id $id: $total with $typed',
        );
      }
      if (isPossible) accepted++;
    }
    // Both must really have happened.
    expect(accepted, inInclusiveRange(200, 800));
  });

  test('several payers: what is left is what is missing', () {
    final random = Random(20261223);
    for (var i = 0; i < 1000; i++) {
      final total = _amount(random);
      final paid = _cut(random, total, _members(random));
      final someone = paid.keys.first;
      final missing = 1 + _below(random, 100000);

      expect(checkPayers(total: _eur(total), paid: _euros(paid)), isNull);
      final problem = checkPayers(
        total: _eur(total + missing),
        paid: _euros(paid),
      );
      expect((problem! as AmountsDoNotAddUp).left, _eur(missing));
      expect(
        checkPayers(
          total: _eur(total + missing),
          paid: _euros({...paid, someone: paid[someone]! + missing}),
        ),
        isNull,
      );
    }
  });
}

/// A random expense and the exact share of each person, as a fraction in minor units.
typedef _Expense = ({
  String id,
  Money total,
  SplitInput input,
  SplitInput shuffled,
  Map<String, (BigInt, BigInt)> ideals,
});

_Expense _randomExpense(Random random, SplitMethod method) {
  final total = _amount(random);
  final members = _members(random);
  final bigTotal = BigInt.from(total);

  _Expense expense(
    SplitInput input,
    SplitInput shuffled,
    Map<String, (BigInt, BigInt)> ideals,
  ) => (
    id: 'expense-${random.nextInt(0x100000000)}',
    total: _eur(total),
    input: input,
    shuffled: shuffled,
    ideals: ideals,
  );

  Map<String, (BigInt, BigInt)> inProportion(Map<String, int> weights) {
    final sum = weights.values.reduce((a, b) => a + b);
    return weights.map(
      (member, weight) =>
          MapEntry(member, (bigTotal * BigInt.from(weight), BigInt.from(sum))),
    );
  }

  switch (method) {
    case SplitMethod.equal:
      return expense(
        EqualSplit(members.toSet()),
        EqualSplit(members.reversed.toSet()),
        inProportion({for (final member in members) member: 1}),
      );
    case SplitMethod.exact:
      final amounts = _cut(random, total, members);
      return expense(
        ExactSplit(_euros(amounts)),
        ExactSplit(_euros(_reversed(amounts))),
        amounts.map(
          (member, amount) =>
              MapEntry(member, (BigInt.from(amount), BigInt.one)),
        ),
      );
    case SplitMethod.percent:
      final basisPoints = _cut(random, 10000, members);
      return expense(
        PercentSplit(basisPoints),
        PercentSplit(_reversed(basisPoints)),
        inProportion(basisPoints),
      );
    case SplitMethod.shares:
      final most = [2, 10, maxShares][random.nextInt(3)];
      final shares = {
        for (final member in members) member: random.nextInt(most + 1),
        members.first: 1 + random.nextInt(most),
      };
      return expense(
        SharesSplit(shares),
        SharesSplit(_reversed(shares)),
        inProportion(shares),
      );
    case SplitMethod.adjustment:
      // Take shares that add up apart: each one is the equal part plus an adjustment. Then lower
      // one adjustment a little, so that the equal part does not come out even.
      final amounts = _cut(random, total, members);
      final equalPart = _below(random, total + 1);
      final adjustments = amounts.map(
        (member, amount) => MapEntry(member, amount - equalPart),
      );
      final lowered = members[random.nextInt(members.length)];
      final extra = _below(random, min(members.length, amounts[lowered]! + 1));
      adjustments[lowered] = adjustments[lowered]! - extra;

      final people = BigInt.from(members.length);
      final rest = BigInt.from(equalPart) * people + BigInt.from(extra);
      return expense(
        AdjustmentSplit(_euros(adjustments)),
        AdjustmentSplit(_euros(_reversed(adjustments))),
        adjustments.map(
          (member, adjustment) => MapEntry(member, (
            rest + BigInt.from(adjustment) * people,
            people,
          )),
        ),
      );
    case SplitMethod.itemized:
      final items = [
        for (var n = 1 + random.nextInt(12); n > 0; n--)
          SplitItem(
            label: 'Item $n',
            amount: _eur(_amount(random)),
            memberIds: _members(random).toSet(),
          ),
      ];
      final sum = items.fold(
        BigInt.zero,
        (sum, item) => sum + BigInt.from(item.amount.amountMinor),
      );
      final ideals = <String, (BigInt, BigInt)>{};
      for (final item in items) {
        final people = BigInt.from(item.memberIds.length);
        for (final member in item.memberIds) {
          final (top, bottom) = ideals[member] ?? (BigInt.zero, sum);
          ideals[member] = (
            top * people +
                bigTotal *
                    BigInt.from(item.amount.amountMinor) *
                    (bottom ~/ sum),
            bottom * people,
          );
        }
      }
      return expense(
        ItemizedSplit(items),
        ItemizedSplit(items.reversed),
        ideals,
      );
  }
}

List<SplitShare> _split(String id, Money total, SplitInput input) {
  final result = computeSplit(expenseId: id, total: total, input: input);
  return (result as ValidSplit).shares;
}

List<(String, Money, int?)> _rows(List<SplitShare> shares) => [
  for (final share in shares) (share.memberId, share.owed, share.weight),
];

/// Between 1 and 20 different members in random order.
List<String> _members(Random random) {
  final all = [for (var i = 0; i < 20; i++) 'member-$i']..shuffle(random);
  return all.sublist(0, 1 + random.nextInt(20));
}

/// From 1 to 10^12, the limit for an expense, and often small.
int _amount(Random random) =>
    1 + _below(random, [20, 100000, 1000000000000][random.nextInt(3)]);

/// A random number from 0 to [max] - 1. `Random.nextInt` stops at 2^32.
int _below(Random random, int max) =>
    (random.nextInt(0x100000) * 0x100000000 + random.nextInt(0x100000000)) %
    max;

/// Cuts [amount] into one part for each member. Parts can be 0.
Map<String, int> _cut(Random random, int amount, List<String> members) {
  final ends = [
    for (var i = 1; i < members.length; i++) _below(random, amount + 1),
    amount,
  ]..sort();
  var start = 0;
  final parts = <String, int>{};
  for (final (i, member) in members.indexed) {
    parts[member] = ends[i] - start;
    start = ends[i];
  }
  return parts;
}

Map<String, V> _reversed<V>(Map<String, V> map) =>
    Map.fromEntries(map.entries.toList().reversed);

Map<String, Money> _euros(Map<String, int> amounts) =>
    amounts.map((member, amount) => MapEntry(member, _eur(amount)));

Money _eur(int amountMinor) => Money(amountMinor, 'EUR');
