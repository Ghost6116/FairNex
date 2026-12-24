import 'package:expense_core/src/allocate.dart';
import 'package:expense_core/src/money.dart';
import 'package:expense_core/src/stable_hash.dart';

/// The most people who can share or pay one expense. The numbers stay small enough for a phone to
/// calculate the shares again on every key press.
const int maxParticipants = 100;

/// The highest percentage of one person in a [PercentSplit], in basis points: 10,000 %.
///
/// More than 100 % is only a sum that does not fit yet. This limit keeps the sum exact: on a phone,
/// numbers near 2^63 would wrap round and could look like 100 %.
const int maxBasisPoints = 1000000;

/// The most shares one person can have in a [SharesSplit]. High enough for a split by income.
const int maxShares = 1000000;

/// The most items an [ItemizedSplit] can have.
const int maxItems = 100;

const int _hundredPercent = 10000;

/// The ways to split an expense. The database stores these names.
enum SplitMethod {
  /// Everyone owes the same.
  equal,

  /// An amount per person.
  exact,

  /// Basis points per person: 10000 is 100 %.
  percent,

  /// A number of shares per person, like 2 for a couple and 1 for a single.
  shares,

  /// Everyone owes the same, plus or minus an amount per person.
  adjustment,

  /// Each item of a receipt has its own people.
  itemized,
}

/// What a person typed to split an expense: one subclass for each [SplitMethod].
///
/// It may be unfinished, for example with amounts that do not add up yet. [computeSplit] says what
/// is missing. All maps and lists are copies that cannot be changed; maps are sorted by member id.
sealed class SplitInput {
  SplitInput._(Iterable<String> memberIds)
    : memberIds = List.unmodifiable(memberIds.toList()..sort());

  /// The input of a saved expense, to edit it again. This is the way back from [ValidSplit].
  ///
  /// [items] are the items of the expense in their saved order; only [SplitMethod.itemized] uses
  /// them. Throws an [ArgumentError] when the weight of a share does not fit [method].
  factory SplitInput.fromStored({
    required SplitMethod method,
    required Iterable<SplitShare> shares,
    Iterable<SplitItem> items = const [],
  }) {
    int weightOf(SplitShare share) =>
        ArgumentError.checkNotNull(share.weight, 'weight');
    return switch (method) {
      SplitMethod.equal => EqualSplit({for (final s in shares) s.memberId}),
      SplitMethod.exact => ExactSplit({
        for (final s in shares) s.memberId: s.owed,
      }),
      SplitMethod.percent => PercentSplit({
        for (final s in shares) s.memberId: weightOf(s),
      }),
      SplitMethod.shares => SharesSplit({
        for (final s in shares) s.memberId: weightOf(s),
      }),
      SplitMethod.adjustment => AdjustmentSplit({
        for (final s in shares) s.memberId: Money(weightOf(s), s.owed.currency),
      }),
      SplitMethod.itemized => ItemizedSplit(items),
    };
  }

  /// Everyone who takes part, sorted.
  final List<String> memberIds;

  /// The method that this input belongs to.
  SplitMethod get method;

  /// What the database stores as `weight`, see [SplitShare.weight].
  int? _weightOf(String memberId) => null;
}

/// Everyone owes the same.
final class EqualSplit extends SplitInput {
  /// Splits equally between [memberIds].
  EqualSplit(Set<String> super.memberIds) : super._();

  @override
  SplitMethod get method => SplitMethod.equal;
}

/// Everyone owes the amount typed for them.
final class ExactSplit extends SplitInput {
  /// Takes an amount for everyone who takes part. Throws a [RangeError] when one is negative.
  ExactSplit(Map<String, Money> amounts)
    : amounts = _sorted(amounts),
      super._(amounts.keys) {
    _checkNoneNegative(amounts.values, 'amounts');
  }

  /// The amount of each person. They have to add up to the total, see [amountLeft].
  final Map<String, Money> amounts;

  @override
  SplitMethod get method => SplitMethod.exact;
}

/// Everyone owes a percentage of the total.
final class PercentSplit extends SplitInput {
  /// Takes basis points for everyone who takes part. Throws a [RangeError] when a value is negative
  /// or above [maxBasisPoints].
  PercentSplit(Map<String, int> basisPoints)
    : basisPoints = _sorted(basisPoints),
      super._(basisPoints.keys) {
    for (final value in basisPoints.values) {
      RangeError.checkValueInInterval(value, 0, maxBasisPoints, 'basisPoints');
    }
  }

  /// The basis points of each person: 3333 is 33.33 %. They have to add up to 10000, see
  /// [basisPointsLeft].
  final Map<String, int> basisPoints;

  @override
  SplitMethod get method => SplitMethod.percent;

  @override
  int? _weightOf(String memberId) => basisPoints[memberId];
}

/// Everyone owes in proportion to their number of shares.
final class SharesSplit extends SplitInput {
  /// Takes the shares of everyone who takes part. Throws a [RangeError] when a number is negative.
  SharesSplit(Map<String, int> shares)
    : shares = _sorted(shares),
      super._(shares.keys) {
    for (final value in shares.values) {
      RangeError.checkNotNegative(value, 'shares');
    }
  }

  /// The number of shares of each person: 0 to [maxShares], and not all 0.
  final Map<String, int> shares;

  @override
  SplitMethod get method => SplitMethod.shares;

  @override
  int? _weightOf(String memberId) => shares[memberId];
}

/// Everyone owes the same, plus or minus an amount.
final class AdjustmentSplit extends SplitInput {
  /// Takes an adjustment for everyone who takes part: zero for those who owe just the equal part.
  AdjustmentSplit(Map<String, Money> adjustments)
    : adjustments = _sorted(adjustments),
      super._(adjustments.keys);

  /// What each person owes on top of the equal part. Below zero: what they owe less.
  final Map<String, Money> adjustments;

  @override
  SplitMethod get method => SplitMethod.adjustment;

  @override
  int? _weightOf(String memberId) => adjustments[memberId]?.amountMinor;
}

/// Everyone owes their part of the items they shared.
///
/// Tax, tip and discount are the difference between the total and the items. They are shared in the
/// same proportion as the items.
final class ItemizedSplit extends SplitInput {
  /// Takes the items of a receipt. Whoever shares at least one of them takes part.
  ItemizedSplit(Iterable<SplitItem> items)
    : items = List.unmodifiable(items),
      super._({for (final item in items) ...item.memberIds});

  /// The items in the order of the receipt.
  final List<SplitItem> items;

  @override
  SplitMethod get method => SplitMethod.itemized;
}

/// One item of a receipt.
final class SplitItem {
  /// Takes an item that [memberIds] share equally.
  SplitItem({
    required this.label,
    required this.amount,
    required Set<String> memberIds,
  }) : memberIds = Set.unmodifiable(memberIds);

  /// The name of the item. It can be empty and does not change the result.
  final String label;

  /// The price without tax and tip that are added to the whole receipt.
  final Money amount;

  /// The people who share this item.
  final Set<String> memberIds;
}

/// What one person owes for an expense: one row of `expense_splits`.
final class SplitShare {
  /// Says that [memberId] owes [owed].
  const SplitShare({required this.memberId, required this.owed, this.weight});

  /// The id of the group member.
  final String memberId;

  /// What this person owes. It can be zero, but not negative.
  final Money owed;

  /// What was typed for this person: basis points for [SplitMethod.percent], a number of shares for
  /// [SplitMethod.shares], signed minor units for [SplitMethod.adjustment], otherwise null.
  final int? weight;
}

/// The answer of [computeSplit]: [ValidSplit] or a [SplitProblem].
sealed class SplitResult {
  const SplitResult();
}

/// The input is complete. This is what gets saved.
final class ValidSplit extends SplitResult {
  ValidSplit._(Iterable<SplitShare> shares)
    : shares = List.unmodifiable(shares);

  /// One share for everyone who takes part, sorted by member id. They add up to the total exactly.
  final List<SplitShare> shares;
}

/// The input is not complete or not possible yet. Normal while someone fills in the form.
sealed class SplitProblem extends SplitResult {
  const SplitProblem();
}

/// The total is zero or negative.
final class TotalNotPositive extends SplitProblem {
  /// Says that the total is missing.
  const TotalNotPositive();
}

/// The total is above [maxEntryMinor].
final class TotalTooLarge extends SplitProblem {
  /// Says that the total is too large.
  const TotalTooLarge();
}

/// Nobody takes part.
final class NoParticipants extends SplitProblem {
  /// Says that nobody takes part.
  const NoParticipants();
}

/// More than [maxParticipants] people share or pay the expense.
final class TooManyParticipants extends SplitProblem {
  /// Says that there are too many people.
  const TooManyParticipants();
}

/// The amounts of an [ExactSplit], or of several payers, do not add up to the total.
final class AmountsDoNotAddUp extends SplitProblem {
  /// Says how much is [left].
  const AmountsDoNotAddUp(this.left);

  /// How much is still to be given to someone. Below zero: how much is too much.
  final Money left;
}

/// The percentages do not add up to 100 %.
final class PercentDoesNotAddUp extends SplitProblem {
  /// Says how many basis points are left.
  const PercentDoesNotAddUp(this.leftBasisPoints);

  /// How much is still to be given to someone. Below zero: how much is too much.
  final int leftBasisPoints;
}

/// Everyone has 0 shares.
final class NoShares extends SplitProblem {
  /// Says that nobody has a share.
  const NoShares();
}

/// Someone has more than [maxShares] shares.
final class TooManyShares extends SplitProblem {
  /// Says that [memberId] has too many shares.
  const TooManyShares(this.memberId);

  /// The first person, by member id, with too many shares.
  final String memberId;
}

/// The adjustments add up to more than the total, so nothing is left to split equally.
final class AdjustmentsTooHigh extends SplitProblem {
  /// Says how much is [left].
  const AdjustmentsTooHigh(this.left);

  /// The total minus all adjustments. Always below zero.
  final Money left;
}

/// Someone has an adjustment above [maxEntryMinor], or below its negative.
final class AdjustmentTooLarge extends SplitProblem {
  /// Says that the adjustment of [memberId] is too large.
  const AdjustmentTooLarge(this.memberId);

  /// The first person, by member id, with such an adjustment.
  final String memberId;
}

/// Someone would owe less than nothing, because their adjustment is lower than minus the equal
/// part.
final class NegativeShares extends SplitProblem {
  /// Says what these people would owe.
  NegativeShares(Map<String, Money> owed) : owed = Map.unmodifiable(owed);

  /// What these people would owe, rounded down. All are below zero. The others are not in here.
  final Map<String, Money> owed;
}

/// There is no item yet.
final class NoItems extends SplitProblem {
  /// Says that there is no item.
  const NoItems();
}

/// There are more than [maxItems] items.
final class TooManyItems extends SplitProblem {
  /// Says that there are too many items.
  const TooManyItems();
}

/// The amount of an item is zero or negative.
final class ItemNotPositive extends SplitProblem {
  /// Says that the item at [index] has no amount above zero.
  const ItemNotPositive(this.index);

  /// The position of the first such item, from 0.
  final int index;
}

/// The amount of an item is above [maxEntryMinor]. That is possible with a large discount.
final class ItemTooLarge extends SplitProblem {
  /// Says that the item at [index] is too large.
  const ItemTooLarge(this.index);

  /// The position of the first such item, from 0.
  final int index;
}

/// Nobody shares an item.
final class ItemWithoutPeople extends SplitProblem {
  /// Says that nobody shares the item at [index].
  const ItemWithoutPeople(this.index);

  /// The position of the first such item, from 0.
  final int index;
}

/// Splits [total] the way [input] says.
///
/// [expenseId] decides who pays a leftover cent of an equal split, also of the equal part of an
/// [AdjustmentSplit]. A form for a new expense therefore makes the id when it opens, so that the
/// preview shows what is saved later. The id never decides whether the input is accepted.
///
/// Throws an [ArgumentError] when the currencies differ, and a [RangeError] when the amounts of an
/// [ExactSplit] add up to more than [Money] can hold. Amounts up to [maxEntryMinor] never do.
SplitResult computeSplit({
  required String expenseId,
  required Money total,
  required SplitInput input,
}) {
  final problem =
      _totalProblem(total) ??
      (input is ItemizedSplit
          ? _itemProblem(input.items, total.currency)
          : null);
  if (problem != null) return problem;
  final memberIds = input.memberIds;
  if (memberIds.isEmpty) return const NoParticipants();
  if (memberIds.length > maxParticipants) return const TooManyParticipants();

  List<int> equalParts(int amount) => allocate(
    amount,
    List.filled(memberIds.length, BigInt.one),
    start: stableHash(expenseId) % memberIds.length,
  );
  List<int> partsByWeight(Iterable<int> weights) =>
      allocate(total.amountMinor, [for (final w in weights) BigInt.from(w)]);

  final List<int> owed;
  switch (input) {
    case EqualSplit():
      owed = equalParts(total.amountMinor);
    case ExactSplit(:final amounts):
      final left = amountLeft(total, amounts.values);
      if (left.amountMinor != 0) return AmountsDoNotAddUp(left);
      owed = [for (final amount in amounts.values) amount.amountMinor];
    case PercentSplit(:final basisPoints):
      final left = basisPointsLeft(basisPoints.values);
      if (left != 0) return PercentDoesNotAddUp(left);
      owed = partsByWeight(basisPoints.values);
    case SharesSplit(:final shares):
      for (final MapEntry(key: memberId, value: count) in shares.entries) {
        if (count > maxShares) return TooManyShares(memberId);
      }
      if (shares.values.every((count) => count == 0)) return const NoShares();
      owed = partsByWeight(shares.values);
    case AdjustmentSplit(:final adjustments):
      for (final MapEntry(key: memberId, value: adjustment)
          in adjustments.entries) {
        if (adjustment.amountMinor.abs() > maxEntryMinor) {
          return AdjustmentTooLarge(memberId);
        }
      }
      final left = amountLeft(total, adjustments.values);
      if (left.amountMinor < 0) return AdjustmentsTooHigh(left);
      // Checked before the leftover cents are handed out. They could lift a share to zero, and then
      // the expense id would decide whether the same numbers are accepted.
      final lowest = left.amountMinor ~/ memberIds.length;
      final negative = {
        for (final MapEntry(key: memberId, value: adjustment)
            in adjustments.entries)
          if (lowest + adjustment.amountMinor < 0)
            memberId: Money(lowest + adjustment.amountMinor, total.currency),
      };
      if (negative.isNotEmpty) return NegativeShares(negative);
      final equal = equalParts(left.amountMinor);
      owed = [
        for (final (i, adjustment) in adjustments.values.indexed)
          equal[i] + adjustment.amountMinor,
      ];
    case ItemizedSplit(:final items):
      owed = allocate(total.amountMinor, _itemWeights(memberIds, items));
  }
  return ValidSplit._([
    for (final (i, memberId) in memberIds.indexed)
      SplitShare(
        memberId: memberId,
        owed: Money(owed[i], total.currency),
        weight: input._weightOf(memberId),
      ),
  ]);
}

/// Checks that what each member [paid] adds up to [total]. Null when all is fine.
///
/// Someone can pay without taking part in the expense. Throws a [RangeError] when an amount is
/// negative, and otherwise like [computeSplit].
SplitProblem? checkPayers({
  required Money total,
  required Map<String, Money> paid,
}) {
  _checkNoneNegative(paid.values, 'paid');
  final problem = _totalProblem(total);
  if (problem != null) return problem;
  if (paid.length > maxParticipants) return const TooManyParticipants();
  final left = amountLeft(total, paid.values);
  return left.amountMinor == 0 ? null : AmountsDoNotAddUp(left);
}

/// [total] minus all [amounts], for the "amount left" of a form. Below zero: too much.
///
/// For the amounts of an [ExactSplit], of several payers, or of the items of a receipt. For items
/// the result is tax and tip, or a discount when it is below zero.
Money amountLeft(Money total, Iterable<Money> amounts) =>
    amounts.fold(total, (left, amount) => left - amount);

/// 100 % minus all [basisPoints], for the "percent left" of a form. Below zero: too much.
///
/// It is exact for values up to [maxBasisPoints].
int basisPointsLeft(Iterable<int> basisPoints) =>
    basisPoints.fold(_hundredPercent, (left, value) => left - value);

SplitProblem? _totalProblem(Money total) => switch (total.amountMinor) {
  <= 0 => const TotalNotPositive(),
  > maxEntryMinor => const TotalTooLarge(),
  _ => null,
};

SplitProblem? _itemProblem(List<SplitItem> items, String currency) {
  if (items.isEmpty) return const NoItems();
  if (items.length > maxItems) return const TooManyItems();
  for (final (i, SplitItem(:amount, :memberIds)) in items.indexed) {
    if (amount.currency != currency) {
      throw ArgumentError.value(amount, 'items', 'is not in $currency');
    }
    if (amount.amountMinor <= 0) return ItemNotPositive(i);
    if (amount.amountMinor > maxEntryMinor) return ItemTooLarge(i);
    if (memberIds.isEmpty) return ItemWithoutPeople(i);
  }
  return null;
}

/// The exact sum of each person's parts of the items.
///
/// The parts are fractions. All are multiplied by the same number, which every count of people
/// divides, so that they become whole and nothing is rounded here.
List<BigInt> _itemWeights(List<String> memberIds, List<SplitItem> items) {
  final factor = items.fold(
    BigInt.one,
    (product, item) => product * BigInt.from(item.memberIds.length),
  );
  final weights = {for (final memberId in memberIds) memberId: BigInt.zero};
  for (final SplitItem(:amount, memberIds: people) in items) {
    final part =
        BigInt.from(amount.amountMinor) *
        (factor ~/ BigInt.from(people.length));
    for (final memberId in people) {
      weights[memberId] = weights[memberId]! + part;
    }
  }
  return weights.values.toList();
}

Map<String, V> _sorted<V>(Map<String, V> map) => Map.unmodifiable({
  for (final key in map.keys.toList()..sort()) key: map[key] as V,
});

void _checkNoneNegative(Iterable<Money> amounts, String name) {
  for (final amount in amounts) {
    RangeError.checkNotNegative(amount.amountMinor, name);
  }
}
