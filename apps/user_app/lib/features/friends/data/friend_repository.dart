import 'package:drift/drift.dart';
import 'package:expense_core/expense_core.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/db/watching.dart';
import 'package:user_app/features/friends/domain/friend.dart';
import 'package:user_app/features/groups/data/group_ledgers.dart';
import 'package:user_app/features/groups/domain/group_type.dart';

part 'friend_repository.g.dart';

/// Reads the friends of one person on this device, with what is open between them. What changes them needs a
/// connection: see `FriendActions`.
class FriendRepository {
  /// Works for the person with the id [_userId], whose data is in [_database].
  FriendRepository(this._database, this._userId);

  final AppDatabase _database;
  final String _userId;

  /// The friends by name. At the end come those who have deleted their account while something was open.
  Stream<List<Friend>> watchAll() => _database
      .watchTables({
        _database.friends,
        _database.groups,
        _database.groupMembers,
        _database.expenses,
        _database.settlements,
        _database.missingGroups,
        _database.syncState,
      }, _readAll)
      .distinct(listEquals);

  /// The friend with the user id [userId]. Null: they are not in the list of [watchAll].
  Stream<Friend?> watch(String userId) => watchAll()
      .map(
        (friends) =>
            friends.where((friend) => friend.userId == userId).firstOrNull,
      )
      .distinct();

  Stream<OpenRequests> watchRequests() =>
      (_database.select(_database.friendRequests)..orderBy([
            (row) => OrderingTerm.desc(row.createdAt),
            (row) => OrderingTerm.asc(row.id),
          ]))
          .watch()
          .map(
            (rows) => OpenRequests(
              incoming: [
                for (final row in rows)
                  if (row.isIncoming)
                    IncomingRequest(
                      id: row.id,
                      userId: row.userId!,
                      name: row.name,
                      avatarPath: row.avatarPath,
                      createdAt: row.createdAt,
                    ),
              ],
              outgoing: [
                for (final row in rows)
                  if (!row.isIncoming)
                    OutgoingRequest(
                      id: row.id,
                      email: row.email!,
                      createdAt: row.createdAt,
                    ),
              ],
            ),
          )
          .distinct();

  Future<List<Friend>> _readAll() async {
    final (:isLoading, :unreadable) = await _database.readMissing();
    final friends = await _database.select(_database.friends).get();
    final groups = {
      for (final row in await _database.select(_database.groups).get())
        row.id: row,
    };
    final membersIn = <String, List<GroupMemberRow>>{};
    for (final row in await _database.select(_database.groupMembers).get()) {
      (membersIn[row.groupId] ??= []).add(row);
    }
    final friendIds = {for (final friend in friends) friend.userId};
    final ledgers = await _database.readLedgers(
      groupIds: {
        for (final group in groups.values)
          if (group.type == GroupType.direct ||
              membersIn[group.id]!.any((m) => friendIds.contains(m.userId)))
            group.id,
      },
    );
    final shared = [
      for (final group in groups.values)
        _SharedGroup(group, membersIn[group.id]!, _userId, ledgers[group.id]),
    ];

    // The first page of a group brings all its people. Before that, every friend can be in it.
    bool isUnknown(String groupId) => switch (groups[groupId]) {
      null => true,
      final group => !group.isComplete && group.cursor == 0,
    };
    bool isAwaited(String groupId) => !unreadable.contains(groupId);
    final isAnyAwaited =
        isLoading || groups.keys.any((id) => isUnknown(id) && isAwaited(id));
    final directGroupIds = {for (final friend in friends) friend.directGroupId};
    return [
      for (final friend in friends)
        _friendFrom(
          friend,
          [for (final group in shared) ?group.partOf(friend.userId)],
          isAwaited: isAwaited,
          isAnyAwaited: isAnyAwaited,
          isAnyUnreadable: unreadable.any(isUnknown),
        ),
      for (final group in shared)
        if (group.row.type == GroupType.direct &&
            !directGroupIds.contains(group.row.id))
          ?_deletedFriendFrom(group),
    ]..sort(_byName);
  }

  Friend _friendFrom(
    FriendRow row,
    List<FriendGroup> groups, {
    required bool Function(String groupId) isAwaited,
    required bool isAnyAwaited,
    required bool isAnyUnreadable,
  }) {
    final (amounts: balances, :isPartial) = _addUp(groups);
    final isLoading =
        isAnyAwaited ||
        groups.any((group) => !group.isComplete && isAwaited(group.groupId));
    return Friend(
      friendshipId: row.id,
      userId: row.userId,
      name: row.name,
      avatarPath: row.avatarPath,
      directGroupId: row.directGroupId,
      groups: groups,
      balances: isLoading ? null : balances,
      isPartial: !isLoading && (isPartial || isAnyUnreadable),
    );
  }

  /// Null when nothing is open any more, or when that is not known yet. After a restored backup, the friend
  /// can be missing until the group is loaded again.
  Friend? _deletedFriendFrom(_SharedGroup group) {
    final other = group.members
        .where((member) => member.userId != _userId)
        .firstOrNull;
    if (other == null) return null;
    final part = group.partOf(other.userId!);
    if (part == null || !part.isComplete) return null;
    final (amounts: balances, :isPartial) = _addUp([part]);
    if (balances.isEmpty && !isPartial) return null;
    return Friend(
      friendshipId: null,
      userId: other.userId!,
      name: other.name,
      avatarPath: null,
      directGroupId: group.row.id,
      groups: [part],
      balances: balances,
      isPartial: isPartial,
    );
  }

  static GroupsTotal _addUp(List<FriendGroup> groups) =>
      totalOfGroups([for (final group in groups) group.balance]);

  static int _byName(Friend a, Friend b) {
    if (a.isAccountDeleted != b.isAccountDeleted) {
      return a.isAccountDeleted ? 1 : -1;
    }
    final byName = (a.name ?? '').toLowerCase().compareTo(
      (b.name ?? '').toLowerCase(),
    );
    return byName != 0 ? byName : a.userId.compareTo(b.userId);
  }
}

/// A group of the person, prepared for looking up one friend after the other.
class _SharedGroup {
  _SharedGroup(
    this.row,
    this.members,
    String userId,
    List<LedgerEntry>? entries,
  ) : _memberIds = {for (final member in members) ?member.userId: member},
      _userId = userId,
      _debts = entries == null
          ? null
          : balancesFrom(
              entries,
              currency: row.defaultCurrency,
              simplify: row.simplifyDebts,
            )?.debts;

  final GroupRow row;
  final List<GroupMemberRow> members;
  final String _userId;
  final Map<String, GroupMemberRow> _memberIds;

  /// Null: the group is still loading, its amounts are too large to add up, or no friend is in it.
  final List<Debt>? _debts;

  /// Null: the friend is not in this group, or has left it with nothing open. As long as that is not known, the
  /// group counts.
  FriendGroup? partOf(String friendId) {
    final friend = _memberIds[friendId];
    if (friend == null) return null;
    final debts = _debts;
    final open = debts == null
        ? null
        : friendBalance([
            (debts: debts, me: _memberIds[_userId]!.id, friend: friend.id),
          ]);
    if (friend.hasLeft && open != null && open.isEmpty) return null;
    return FriendGroup(
      groupId: row.id,
      name: row.name,
      type: row.type,
      memberCount: members.where((member) => !member.hasLeft).length,
      isComplete: row.isComplete,
      balance: open == null
          ? null
          : open.firstOrNull ?? Money(0, row.defaultCurrency),
    );
  }
}

/// The friends of the person who uses this device. Null when nobody does.
@Riverpod(keepAlive: true)
FriendRepository? friendRepository(Ref ref) =>
    forCurrentPerson(ref, FriendRepository.new);
