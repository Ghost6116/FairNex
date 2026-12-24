import 'package:expense_core/expense_core.dart';
import 'package:flutter/foundation.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/expenses/domain/day.dart';
import 'package:user_app/features/settle_up/domain/payment_method.dart';

/// A payment between two members, or a row that undoes one. Neither ever changes.
@immutable
class Payment {
  const Payment({
    required this.id,
    required this.groupId,
    required this.fromMember,
    required this.toMember,
    required this.amount,
    required this.method,
    required this.note,
    required this.day,
    required this.createdBy,
    required this.createdAt,
    required this.reversesId,
    required this.isUndone,
    required this.canUndo,
    required this.counts,
    required this.isWaiting,
    required this.rejected,
  });

  /// The longest note, in characters as the server counts them.
  static const maxNoteLength = 200;

  final String id;
  final String groupId;

  /// The member who paid.
  final String fromMember;

  /// The member who got the money.
  final String toMember;
  final Money amount;
  final PaymentMethod method;
  final String? note;
  final Day day;

  /// Who recorded it, as a member id. It can be somebody else than the two.
  final String createdBy;

  /// Orders the expenses and payments of one day.
  final DateTime createdAt;

  /// The payment that this row undoes. Null: it is a payment.
  final String? reversesId;

  /// Whether another row undoes this payment. Together they change nothing.
  final bool isUndone;

  /// Whether the person can undo it now. Not a payment that was rejected: it has "Try again" and "Discard".
  final bool canUndo;

  /// Whether it is in the balances. It is not when it has another currency than the group. The server refuses
  /// that one.
  final bool counts;

  /// Whether the others do not see it yet.
  final bool isWaiting;

  /// Set when it is "Not saved for the others".
  final RejectedChange? rejected;

  @override
  bool operator ==(Object other) =>
      other is Payment &&
      other.id == id &&
      other.groupId == groupId &&
      other.fromMember == fromMember &&
      other.toMember == toMember &&
      other.amount == amount &&
      other.method == method &&
      other.note == note &&
      other.day == day &&
      other.createdBy == createdBy &&
      other.createdAt == createdAt &&
      other.reversesId == reversesId &&
      other.isUndone == isUndone &&
      other.canUndo == canUndo &&
      other.counts == counts &&
      other.isWaiting == isWaiting &&
      other.rejected == rejected;

  @override
  int get hashCode =>
      Object.hash(id, createdAt, isUndone, canUndo, isWaiting, rejected);
}

/// Why a payment could not be recorded or undone on this device.
enum PaymentProblem {
  /// The group or the payment is no longer here.
  gone,

  /// The group has another currency than the form, perhaps since a moment ago.
  anotherCurrency,

  /// One of the two has left the group. They have to be added again first.
  memberLeft,

  /// The payment to undo is "Not saved for the others". It can only be tried again or discarded.
  notSaved,
}

class PaymentException implements Exception {
  const PaymentException(this.problem);

  final PaymentProblem problem;

  @override
  String toString() => 'PaymentException(${problem.name})';
}
