import 'package:expense_core/expense_core.dart';
import 'package:flutter/foundation.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/expenses/domain/day.dart';

/// What a person typed for a new expense, or for a new version of one.
@immutable
class ExpenseDraft {
  const ExpenseDraft({
    required this.id,
    required this.groupId,
    required this.description,
    required this.total,
    required this.day,
    required this.paid,
    required this.split,
  });

  /// The longest description, in characters as the server counts them.
  static const maxDescriptionLength = 200;

  /// The longest name of an item. An item needs one.
  static const maxLabelLength = 100;

  /// A new id when the form opens, so that the preview hands out the leftover cents like the saved expense, and
  /// a second tap on "Save" does not make a second expense.
  final String id;
  final String groupId;
  final String description;

  /// In the currency of the group.
  final Money total;
  final Day day;

  /// What each payer paid, by member id. It adds up to the total.
  final Map<String, Money> paid;
  final SplitInput split;
}

/// An expense in the list of a group.
@immutable
class ExpenseEntry {
  const ExpenseEntry({
    required this.id,
    required this.groupId,
    required this.description,
    required this.total,
    required this.day,
    required this.createdAt,
    required this.payers,
    required this.myPart,
    required this.counts,
    required this.isDeleted,
    required this.isWaiting,
    required this.rejected,
  });

  final String id;
  final String groupId;
  final String description;
  final Money total;
  final Day day;

  /// Orders the expenses and payments of one day.
  final DateTime createdAt;

  /// What each payer paid, by member id.
  final Map<String, Money> payers;

  /// Above zero: the person lent it to others. Below zero: they borrowed it. Null: they have nothing to do with
  /// this expense.
  final Money? myPart;

  /// Whether it is in the balances. A deleted one is not, and neither is one that has another currency than the
  /// group. The server refuses that one.
  final bool counts;

  /// Only together with [rejected]: the others still see this expense, because somebody in it has left. It
  /// comes back with "Discard".
  final bool isDeleted;

  /// Whether the others do not see the last change yet.
  final bool isWaiting;

  /// Set when the last change is "Not saved for the others".
  final RejectedChange? rejected;

  @override
  bool operator ==(Object other) =>
      other is ExpenseEntry &&
      other.id == id &&
      other.groupId == groupId &&
      other.description == description &&
      other.total == total &&
      other.day == day &&
      other.createdAt == createdAt &&
      mapEquals(other.payers, payers) &&
      other.myPart == myPart &&
      other.counts == counts &&
      other.isDeleted == isDeleted &&
      other.isWaiting == isWaiting &&
      other.rejected == rejected;

  @override
  int get hashCode =>
      Object.hash(id, description, total, day, myPart, isWaiting, rejected);
}

/// An expense between the person and a friend, for the page of the friend.
@immutable
class SharedExpense {
  const SharedExpense({required this.expense, required this.between});

  final ExpenseEntry expense;

  /// Above zero: the friend owes the person this much for the expense. Below zero: the other way round. Never
  /// zero.
  final Money between;

  @override
  bool operator ==(Object other) =>
      other is SharedExpense &&
      other.expense == expense &&
      other.between == between;

  @override
  int get hashCode => Object.hash(expense, between);
}

/// One expense with everything in it.
@immutable
class ExpenseDetails {
  const ExpenseDetails({
    required this.entry,
    required this.shares,
    required this.split,
    required this.createdBy,
    required this.updatedBy,
    required this.updatedAt,
    required this.areAmountsLocked,
  });

  final ExpenseEntry entry;

  /// What everybody owes, sorted by member id.
  final List<SplitShare> shares;

  /// What was typed, to edit it again. An [ItemizedSplit] has the items.
  final SplitInput split;

  /// Who added it, as a member id.
  final String createdBy;

  /// Who changed it last, as a member id.
  final String updatedBy;
  final DateTime updatedAt;

  /// Somebody in it has left the group. Only the description and the day can change until they are added again,
  /// and it cannot be deleted.
  final bool areAmountsLocked;

  @override
  bool operator ==(Object other) =>
      other is ExpenseDetails &&
      other.entry == entry &&
      listEquals(other._shareValues, _shareValues) &&
      other.split.method == split.method &&
      listEquals(other._itemValues, _itemValues) &&
      other.createdBy == createdBy &&
      other.updatedBy == updatedBy &&
      other.updatedAt == updatedAt &&
      other.areAmountsLocked == areAmountsLocked;

  @override
  int get hashCode =>
      Object.hash(entry, updatedAt, areAmountsLocked, _shareValues.length);

  // The types of expense_core have no equality.
  List<Object> get _shareValues => [
    for (final share in shares) (share.memberId, share.owed, share.weight),
  ];

  List<Object> get _itemValues => switch (split) {
    ItemizedSplit(:final items) => [
      for (final item in items)
        (item.label, item.amount, (item.memberIds.toList()..sort()).join(' ')),
    ],
    _ => const [],
  };
}

/// Why an expense could not be saved or deleted on this device.
enum ExpenseProblem {
  /// The group is no longer here. Somebody can have deleted it while the form was open.
  groupGone,

  /// Somebody has deleted the expense. It stays deleted.
  deleted,

  /// The group has another currency than the form, perhaps since a moment ago.
  anotherCurrency,

  /// Somebody in the expense has left the group. They have to be added again before the amounts can change.
  memberLeft,

  /// Too many people and items for one expense. It has to become two.
  tooLarge,
}

class ExpenseException implements Exception {
  const ExpenseException(this.problem);

  final ExpenseProblem problem;

  @override
  String toString() => 'ExpenseException(${problem.name})';
}
