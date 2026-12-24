import 'package:expense_core/expense_core.dart';
import 'package:flutter/foundation.dart';
import 'package:user_app/features/groups/domain/group_type.dart';

/// A friend with everything that is open between the two.
@immutable
class Friend {
  const Friend({
    required this.friendshipId,
    required this.userId,
    required this.name,
    required this.avatarPath,
    required this.directGroupId,
    required this.groups,
    required this.balances,
    required this.isPartial,
  });

  /// Names the friendship, to end it. Null: the friend has deleted the account. They stay in the list until the
  /// balance in the hidden group is zero.
  final String? friendshipId;
  final String userId;

  /// Null: the account is deleted, or has no name yet.
  final String? name;
  final String? avatarPath;

  /// The hidden group of the two, for expenses and payments without a group.
  final String? directGroupId;

  /// The groups that both are in, with the hidden one. That one has the type [GroupType.direct].
  final List<FriendGroup> groups;

  /// What is open in all [groups] together, one amount for each currency. Above zero: the friend owes the
  /// person. Empty and not [isPartial]: they are settled up. Null: a group is still loading.
  final List<Money>? balances;

  /// Whether something is left out of [balances], because the balance of a group is not available, or a total
  /// is too large. Say so next to them.
  final bool isPartial;

  bool get isAccountDeleted => friendshipId == null;

  @override
  bool operator ==(Object other) =>
      other is Friend &&
      other.friendshipId == friendshipId &&
      other.userId == userId &&
      other.name == name &&
      other.avatarPath == avatarPath &&
      other.directGroupId == directGroupId &&
      listEquals(other.groups, groups) &&
      listEquals(other.balances, balances) &&
      other.isPartial == isPartial;

  @override
  int get hashCode =>
      Object.hash(friendshipId, userId, name, Object.hashAll(groups));
}

/// A group that the person shares with a friend.
@immutable
class FriendGroup {
  const FriendGroup({
    required this.groupId,
    required this.name,
    required this.type,
    required this.memberCount,
    required this.isComplete,
    required this.balance,
  });

  final String groupId;

  /// Null exactly for the hidden group.
  final String? name;
  final GroupType type;

  /// Without those who left.
  final int memberCount;

  /// False while parts of the group are loading, or when this app cannot read them.
  final bool isComplete;

  /// Above zero: the friend owes the person in this group. Below zero: the other way round. Null: the group is
  /// still loading, or, when it is complete, "Balance not available".
  final Money? balance;

  @override
  bool operator ==(Object other) =>
      other is FriendGroup &&
      other.groupId == groupId &&
      other.name == name &&
      other.type == type &&
      other.memberCount == memberCount &&
      other.isComplete == isComplete &&
      other.balance == balance;

  @override
  int get hashCode =>
      Object.hash(groupId, name, type, memberCount, isComplete, balance);
}

/// The open friend requests in both directions, the newest first.
@immutable
class OpenRequests {
  const OpenRequests({required this.incoming, required this.outgoing});

  final List<IncomingRequest> incoming;
  final List<OutgoingRequest> outgoing;

  @override
  bool operator ==(Object other) =>
      other is OpenRequests &&
      listEquals(other.incoming, incoming) &&
      listEquals(other.outgoing, outgoing);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(incoming), Object.hashAll(outgoing));
}

/// Somebody wants to be a friend of the person.
@immutable
class IncomingRequest {
  const IncomingRequest({
    required this.id,
    required this.userId,
    required this.name,
    required this.avatarPath,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String? name;
  final String? avatarPath;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      other is IncomingRequest &&
      other.id == id &&
      other.userId == userId &&
      other.name == name &&
      other.avatarPath == avatarPath &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, userId, name, avatarPath, createdAt);
}

/// The person has asked somebody. Nobody can see whether the address has an account, or whether the other one
/// has declined.
@immutable
class OutgoingRequest {
  const OutgoingRequest({
    required this.id,
    required this.email,
    required this.createdAt,
  });

  final String id;
  final String email;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      other is OutgoingRequest &&
      other.id == id &&
      other.email == email &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, email, createdAt);
}

/// The [typed] email address in the form in which it is asked for. Null: this is no address.
String? friendEmailFrom(String typed) {
  final email = typed.trim().toLowerCase();
  return email.length <= 254 && _email.hasMatch(email) ? email : null;
}

final _email = RegExp(r'^[^\s@]+@[^\s@]+$');
