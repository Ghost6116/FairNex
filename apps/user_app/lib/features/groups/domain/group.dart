import 'package:expense_core/expense_core.dart';
import 'package:flutter/foundation.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/groups/domain/group_type.dart';

/// A group as this device has it.
@immutable
class Group {
  const Group({
    required this.id,
    required this.name,
    required this.type,
    required this.currency,
    required this.simplifyDebts,
    required this.isNew,
    required this.isComplete,
    required this.waiting,
    required this.rejected,
  });

  /// The longest name, in characters as the server counts them.
  static const maxNameLength = 80;

  /// The most people in one group. Those who left do not count.
  static const maxMembers = 100;

  /// The most people that a group can ever have, with those who left. Every load brings all of them.
  static const maxMembersEver = 500;

  final String id;

  /// Null exactly for the hidden group of two friends.
  final String? name;
  final GroupType type;

  /// The ISO 4217 code of all amounts in the group.
  final String currency;

  /// Whether the group shows as few debts as possible, instead of who paid for whom.
  final bool simplifyDebts;

  /// Whether the server does not have the group yet. Only then the currency can change without a connection.
  final bool isNew;

  /// False while parts of the group are loading. It stays so when this app cannot read them. Do not show an
  /// amount that is added up from the group then.
  final bool isComplete;

  /// How many changes in the group the others do not see yet, without the rejected ones.
  final int waiting;

  /// The changes in the group that are "Not saved for the others".
  final List<RejectedChange> rejected;

  @override
  bool operator ==(Object other) =>
      other is Group &&
      other.id == id &&
      other.name == name &&
      other.type == type &&
      other.currency == currency &&
      other.simplifyDebts == simplifyDebts &&
      other.isNew == isNew &&
      other.isComplete == isComplete &&
      other.waiting == waiting &&
      listEquals(other.rejected, rejected);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    type,
    currency,
    simplifyDebts,
    isNew,
    isComplete,
    waiting,
    Object.hashAll(rejected),
  );
}

/// Somebody in a group.
@immutable
class GroupMember {
  const GroupMember({
    required this.id,
    required this.userId,
    required this.name,
    required this.avatarPath,
    required this.isMe,
    required this.isOwner,
    required this.hasLeft,
    required this.isWaiting,
    required this.rejected,
  });

  /// The longest name of somebody without an account.
  static const maxNameLength = 50;

  /// Names the person in this group. Expenses and payments use it.
  final String id;

  /// The account of the person. Null: a placeholder, somebody without one.
  final String? userId;

  /// Null: the account is deleted.
  final String? name;
  final String? avatarPath;
  final bool isMe;
  final bool isOwner;

  /// Somebody who left stays in the old expenses. Nobody can choose them for a new one.
  final bool hasLeft;

  /// Whether the others do not see the last change of this member yet.
  final bool isWaiting;

  /// Set when the last change of this member is "Not saved for the others".
  final RejectedChange? rejected;

  bool get isPlaceholder => userId == null;

  @override
  bool operator ==(Object other) =>
      other is GroupMember &&
      other.id == id &&
      other.userId == userId &&
      other.name == name &&
      other.avatarPath == avatarPath &&
      other.isMe == isMe &&
      other.isOwner == isOwner &&
      other.hasLeft == hasLeft &&
      other.isWaiting == isWaiting &&
      other.rejected == rejected;

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    name,
    avatarPath,
    isMe,
    isOwner,
    hasLeft,
    isWaiting,
    rejected,
  );
}

/// A group in the list of all groups.
@immutable
class GroupListEntry {
  const GroupListEntry({
    required this.group,
    required this.memberCount,
    required this.balance,
  });

  final Group group;

  /// Without those who left.
  final int memberCount;

  /// Above zero: the person gets money back. Below zero: they owe it. Null: the group is still loading, or,
  /// when it is complete, "Balance not available", because the amounts are too large to add up.
  final Money? balance;

  @override
  bool operator ==(Object other) =>
      other is GroupListEntry &&
      other.group == group &&
      other.memberCount == memberCount &&
      other.balance == balance;

  @override
  int get hashCode => Object.hash(group, memberCount, balance);
}

/// What the person gets back and owes in all groups together, with one amount for each currency. A currency in
/// which it is nothing is left out.
@immutable
class OverallBalance {
  /// Adds up the [balances] of the person in the groups. Null stands for one that is not available.
  factory OverallBalance(List<Money?> balances) {
    final known = balances.nonNulls;
    final net = totalOfGroups(balances);
    final owedToMe = totalOfGroups(known.where((b) => b.amountMinor > 0));
    final iOwe = totalOfGroups([
      for (final Money(:amountMinor, :currency) in known)
        if (amountMinor < 0) Money(-amountMinor, currency),
    ]);
    return OverallBalance._(
      net: net.amounts,
      owedToMe: owedToMe.amounts,
      iOwe: iOwe.amounts,
      isPartial: net.isPartial || owedToMe.isPartial || iOwe.isPartial,
    );
  }

  const OverallBalance._({
    required this.net,
    required this.owedToMe,
    required this.iOwe,
    required this.isPartial,
  });

  /// Above zero: the person gets money back.
  final List<Money> net;

  /// The groups in which the person gets money back.
  final List<Money> owedToMe;

  /// The groups in which the person owes money. The amounts are above zero.
  final List<Money> iOwe;

  /// Whether something is left out, because the balance of a group is not available, or a total is too large.
  /// Say so next to the amounts.
  final bool isPartial;

  @override
  bool operator ==(Object other) =>
      other is OverallBalance &&
      listEquals(other.net, net) &&
      listEquals(other.owedToMe, owedToMe) &&
      listEquals(other.iOwe, iOwe) &&
      other.isPartial == isPartial;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(net),
    Object.hashAll(owedToMe),
    Object.hashAll(iOwe),
    isPartial,
  );
}

/// Who gets money back in a group, and who owes whom.
@immutable
class GroupBalances {
  const GroupBalances({required this.nets, required this.debts});

  /// The balance of every member by id, also of those who left. Above zero: they get money back.
  final Map<String, Money> nets;

  /// Who owes whom, the way the group shows it.
  final List<Debt> debts;

  @override
  bool operator ==(Object other) =>
      other is GroupBalances &&
      mapEquals(other.nets, nets) &&
      listEquals(other.debts, debts);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(nets.values), Object.hashAll(debts));
}

/// Why somebody cannot leave a group, or be removed from it, right now.
enum LeaveProblem {
  /// The balances are not known yet.
  loading,

  /// The amounts in the group are too large to add up.
  noBalance,

  /// A change in the group waits or was rejected. It can change the balances.
  unsavedChanges,

  /// They still owe somebody, or somebody owes them. That is also possible with a balance of zero, when debts
  /// go round in a circle.
  openBalance,
}

/// One group with its people.
@immutable
class GroupDetails {
  const GroupDetails({
    required this.group,
    required this.members,
    required this.balances,
  });

  final Group group;

  /// First the person who uses this device, then the others by name, and at the end those who left.
  final List<GroupMember> members;

  /// Null: the group is still loading, or, when it is complete, "Balance not available", because the amounts
  /// are too large to add up.
  final GroupBalances? balances;

  /// Why the member [memberId] cannot leave now. Null: they can. The way out of a hidden group is to end the
  /// friendship.
  LeaveProblem? leaveProblemOf(String memberId) {
    final balances = this.balances;
    if (balances == null) {
      return group.isComplete ? LeaveProblem.noBalance : LeaveProblem.loading;
    }
    if (group.waiting > 0 || group.rejected.isNotEmpty) {
      return LeaveProblem.unsavedChanges;
    }
    final isInDebt = balances.debts.any(
      (debt) => debt.debtor == memberId || debt.creditor == memberId,
    );
    return isInDebt || openBalanceOf(memberId, balances.nets) != null
        ? LeaveProblem.openBalance
        : null;
  }

  @override
  bool operator ==(Object other) =>
      other is GroupDetails &&
      other.group == group &&
      listEquals(other.members, members) &&
      other.balances == balances;

  @override
  int get hashCode => Object.hash(group, Object.hashAll(members), balances);
}

/// A group that is gone, for example because the owner has deleted it, while changes still waited in it.
@immutable
class LostGroup {
  const LostGroup({
    required this.groupId,
    required this.name,
    required this.changes,
  });

  final String groupId;

  /// The name of the group, or of the friend for a hidden one.
  final String? name;

  /// How many changes were not saved for the others.
  final int changes;

  @override
  bool operator ==(Object other) =>
      other is LostGroup &&
      other.groupId == groupId &&
      other.name == name &&
      other.changes == changes;

  @override
  int get hashCode => Object.hash(groupId, name, changes);
}

/// Why a group could not be changed on this device.
enum GroupProblem {
  /// The group is no longer here. Somebody can have deleted it while the form was open.
  gone,

  /// The group has [Group.maxMembers] people already, or [Group.maxMembersEver] with those who left. Somebody
  /// who comes back needs a place too.
  full,

  /// Only accepted friends can be added.
  notAFriend,

  /// The group has an expense or a payment already, so its currency stays.
  hasAmounts,
}

class GroupException implements Exception {
  const GroupException(this.problem);

  final GroupProblem problem;

  @override
  String toString() => 'GroupException(${problem.name})';
}
