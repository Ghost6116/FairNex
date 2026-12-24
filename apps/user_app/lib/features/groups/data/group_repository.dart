import 'package:drift/drift.dart';
import 'package:expense_core/expense_core.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/db/watching.dart';
import 'package:user_app/core/sync/group_sync.dart';
import 'package:user_app/core/sync/ids.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart' show Json;
import 'package:user_app/core/sync/text_line.dart';
import 'package:user_app/features/groups/data/group_ledgers.dart';
import 'package:user_app/features/groups/domain/group.dart';
import 'package:user_app/features/groups/domain/group_type.dart';
import 'package:uuid/uuid.dart';

part 'group_repository.g.dart';

/// Reads and saves the groups of one person and the people in them on this device. It works offline: the sync
/// sends the changes.
///
/// Every method that changes a group fails with a [GroupException] when that is not possible any more, and with
/// an [ArgumentError] for what a form has to check first.
class GroupRepository {
  /// Works for the person with the id [_userId], whose data is in [_database].
  GroupRepository(this._database, this._userId);

  final AppDatabase _database;
  final String _userId;

  /// All groups except the hidden ones, the newest first.
  Stream<List<GroupListEntry>> watchAll() =>
      _database.watchTables(_tables, _readAll).distinct(listEquals);

  /// What the person gets back and owes in all groups together, also in the hidden ones. Null: it is not known
  /// yet, because this device has never synced or a group is still loading.
  Stream<OverallBalance?> watchOverall() => _database.watchTables({
    ..._tables,
    _database.missingGroups,
    _database.syncState,
  }, _readOverall).distinct();

  /// One group with its people. Null: it is not on this device, or not any more.
  Stream<GroupDetails?> watch(String groupId) =>
      _database.watchTables(_tables, () => _read(groupId)).distinct();

  /// Payers and splits only ever change together with their expense.
  late final _tables = <TableInfo<Table, Object?>>{
    _database.groups,
    _database.groupMembers,
    _database.expenses,
    _database.settlements,
    _database.outbox,
  };

  /// The groups that went away with changes that were never saved for the others, until [dismissLost].
  Stream<List<LostGroup>> watchLost() => _database
      .select(_database.lostChanges)
      .watch()
      .map(
        (rows) => [
          for (final row in rows)
            LostGroup(
              groupId: row.groupId,
              name: row.name,
              changes: row.changes,
            ),
        ],
      );

  /// The person has seen that changes in the group [groupId] are lost.
  Future<void> dismissLost(String groupId) => (_database.delete(
    _database.lostChanges,
  )..where((row) => row.groupId.equals(groupId))).go();

  /// Creates a group with the person as its owner, and returns its id. [friendIds] are the user ids of friends,
  /// and [placeholders] the names of people without an account.
  Future<String> create({
    required String name,
    required GroupType type,
    required String currency,
    bool simplifyDebts = false,
    Set<String> friendIds = const {},
    List<String> placeholders = const [],
  }) => _database.transaction(() async {
    _checkName(name, Group.maxNameLength);
    _checkType(type);
    _checkCurrency(currency);
    final id = const Uuid().v4();
    final now = DateTime.now().toUtc();
    final group = GroupRow(
      id: id,
      name: cleanLine(name),
      type: type,
      defaultCurrency: currency,
      simplifyDebts: simplifyDebts,
      createdBy: _userId,
      createdAt: now,
      updatedAt: now,
      cursor: 0,
      isComplete: true,
    );
    await _database.into(_database.groups).insert(group);
    await _database.noteChange(
      OutboxKind.group,
      id,
      groupId: id,
      changes: GroupSync.fieldsOf(group),
    );

    final profile = await (_database.select(
      _database.profiles,
    )..where((row) => row.id.equals(_userId))).getSingleOrNull();
    // The server makes the same row by itself, so this one is not sent.
    await _database
        .into(_database.groupMembers)
        .insert(
          GroupMembersCompanion.insert(
            id: memberIdOf(groupId: id, userId: _userId),
            groupId: id,
            userId: Value(_userId),
            name: Value(profile?.displayName),
            avatarPath: Value(profile?.avatarPath),
            isOwner: const Value(true),
          ),
        );
    for (final friendId in friendIds) {
      await addFriend(id, friendId);
    }
    for (final placeholder in placeholders) {
      await addPlaceholder(id, placeholder);
    }
    return id;
  });

  /// Changes the name, the type or whether debts are simplified. What is null stays as it is.
  Future<void> edit(
    String groupId, {
    String? name,
    GroupType? type,
    bool? simplifyDebts,
  }) {
    if (name != null) _checkName(name, Group.maxNameLength);
    if (type != null) _checkType(type);
    return _edit(groupId, {
      if (name != null) 'name': cleanLine(name),
      'type': ?type?.name,
      'simplify_debts': ?simplifyDebts,
    });
  }

  /// Changes the currency of a group that the server does not have yet. Returns false, and changes nothing,
  /// when it has the group: then only the server can say whether nobody has added an expense in the meantime.
  /// `GroupActions.changeCurrency` does both.
  Future<bool> changeCurrencyOfNew(String groupId, String currency) {
    _checkCurrency(currency);
    return _database.transaction(() async {
      final group = await _row(groupId);
      if (group == null) throw const GroupException(GroupProblem.gone);
      if (group.rev != null || group.type == GroupType.direct) return false;
      if (currency != group.defaultCurrency && await _hasAmounts(groupId)) {
        throw const GroupException(GroupProblem.hasAmounts);
      }
      await _edit(groupId, {'default_currency': currency});
      return true;
    });
  }

  /// Adds the friend with the user id [friendId] to a group, also one who has left it. Returns the id of the
  /// member.
  Future<String> addFriend(String groupId, String friendId) =>
      _database.transaction(() async {
        await _groupOf(groupId);
        final id = memberIdOf(groupId: groupId, userId: friendId);
        final member = await _memberOf(id);
        if (member != null && !member.hasLeft) return id;

        final friend = await (_database.select(
          _database.friends,
        )..where((row) => row.userId.equals(friendId))).getSingleOrNull();
        if (friend == null) throw const GroupException(GroupProblem.notAFriend);
        await _saveMember(
          GroupMembersCompanion.insert(
            id: id,
            groupId: groupId,
            userId: Value(friendId),
            name: Value(friend.name),
            avatarPath: Value(friend.avatarPath),
            hasLeft: const Value(false),
          ),
          needsPlace: true,
        );
        return id;
      });

  /// Adds somebody without an account to a group. Returns the id of the member.
  Future<String> addPlaceholder(String groupId, String name) {
    _checkName(name, GroupMember.maxNameLength);
    return _database.transaction(() async {
      await _groupOf(groupId);
      final id = const Uuid().v4();
      await _saveMember(
        GroupMembersCompanion.insert(
          id: id,
          groupId: groupId,
          name: Value(cleanLine(name)),
        ),
        needsPlace: true,
      );
      return id;
    });
  }

  /// Gives somebody without an account another [name]. If they were removed, they are in the group again, also
  /// with the same name.
  Future<void> renamePlaceholder(String memberId, String name) {
    _checkName(name, GroupMember.maxNameLength);
    return _database.transaction(() async {
      final member = await _memberOf(memberId);
      if (member == null) throw const GroupException(GroupProblem.gone);
      if (member.userId != null) throw ArgumentError('This is no placeholder');
      final clean = cleanLine(name);
      if (member.name == clean && !member.hasLeft) return;
      await _saveMember(
        GroupMembersCompanion.insert(
          id: memberId,
          groupId: member.groupId,
          name: Value(clean),
          hasLeft: const Value(false),
        ),
        needsPlace: member.hasLeft,
      );
    });
  }

  Future<void> _edit(
    String groupId,
    Json typed,
  ) => _database.transaction(() async {
    final group = await _groupOf(groupId);
    final waiting = await _database.changeOf(OutboxKind.group, groupId);
    final saved = GroupSync.fieldsOf(group);
    final unsaved = waiting?.fields ?? const {};
    // Saving the same again must not undo what somebody else has changed since.
    final changes = {
      for (final MapEntry(:key, :value) in typed.entries)
        if (value != saved[key] || unsaved.containsKey(key)) key: value,
    };
    if (changes.isEmpty) return;

    final after = {...saved, ...changes};
    await (_database.update(
      _database.groups,
    )..where((row) => row.id.equals(groupId))).write(
      GroupsCompanion(
        name: Value(after['name']! as String),
        type: Value(GroupType.values.byName(after['type']! as String)),
        defaultCurrency: Value(after['default_currency']! as String),
        simplifyDebts: Value(after['simplify_debts']! as bool),
      ),
    );
    await _database.noteChange(
      OutboxKind.group,
      groupId,
      groupId: groupId,
      changes: changes,
    );
  });

  Future<void> _saveMember(
    GroupMembersCompanion member, {
    required bool needsPlace,
  }) async {
    final groupId = member.groupId.value;
    if (needsPlace) {
      final all = await (_database.select(
        _database.groupMembers,
      )..where((row) => row.groupId.equals(groupId))).get();
      final active = all.where((row) => !row.hasLeft);
      final isNew = all.every((row) => row.id != member.id.value);
      if (active.length >= Group.maxMembers ||
          isNew && all.length >= Group.maxMembersEver) {
        throw const GroupException(GroupProblem.full);
      }
    }
    await _database.into(_database.groupMembers).insertOnConflictUpdate(member);
    await _database.noteChange(
      OutboxKind.member,
      member.id.value,
      groupId: groupId,
    );
  }

  /// Whether something in the group has the currency that it has now. The server asks the same.
  Future<bool> _hasAmounts(String groupId) async {
    final expenses = await _database.expenses
        .count(
          where: (row) =>
              row.groupId.equals(groupId) & row.isDeleted.equals(false),
        )
        .getSingle();
    final payments = await _database.settlements
        .count(where: (row) => row.groupId.equals(groupId))
        .getSingle();
    return expenses + payments > 0;
  }

  Future<GroupRow?> _row(String groupId) => (_database.select(
    _database.groups,
  )..where((row) => row.id.equals(groupId))).getSingleOrNull();

  /// The group, if somebody can change it. A hidden group cannot be changed.
  Future<GroupRow> _groupOf(String groupId) async {
    final group = await _row(groupId);
    if (group == null) throw const GroupException(GroupProblem.gone);
    if (group.type == GroupType.direct) {
      throw ArgumentError('A hidden group cannot be changed');
    }
    return group;
  }

  Future<GroupMemberRow?> _memberOf(String memberId) => (_database.select(
    _database.groupMembers,
  )..where((row) => row.id.equals(memberId))).getSingleOrNull();

  Future<List<GroupListEntry>> _readAll() async {
    final groups =
        await (_database.select(_database.groups)
              ..where((row) => row.type.equalsValue(GroupType.direct).not())
              ..orderBy([
                (row) => OrderingTerm.desc(row.createdAt),
                (row) => OrderingTerm.asc(row.id),
              ]))
            .get();
    final members = _database.groupMembers;
    final count = members.id.count();
    final counts = {
      for (final row
          in await (_database.selectOnly(members)
                ..addColumns([members.groupId, count])
                ..where(members.hasLeft.equals(false))
                ..groupBy([members.groupId]))
              .get())
        row.read(members.groupId)!: row.read(count)!,
    };
    final changes = <String, List<OutboxRow>>{};
    for (final change in await _database.select(_database.outbox).get()) {
      if (change.groupId case final id?) (changes[id] ??= []).add(change);
    }
    final balances = await _database.readBalancesOf(_userId);
    return [
      for (final row in groups)
        GroupListEntry(
          group: _groupFrom(row, changes[row.id] ?? const []),
          memberCount: counts[row.id] ?? 0,
          balance: balances[row.id],
        ),
    ];
  }

  Future<OverallBalance?> _readOverall() async {
    final (:isLoading, :unreadable) = await _database.readMissing();
    if (isLoading) return null;
    final groups = await _database.select(_database.groups).get();
    if (groups.any((g) => !g.isComplete && !unreadable.contains(g.id))) {
      return null;
    }
    final balances = await _database.readBalancesOf(_userId);
    return OverallBalance([
      for (final id in {for (final group in groups) group.id, ...unreadable})
        balances[id],
    ]);
  }

  Future<GroupDetails?> _read(String groupId) async {
    final group = await _row(groupId);
    if (group == null) return null;
    final changes = await (_database.select(
      _database.outbox,
    )..where((row) => row.groupId.equals(groupId))).get();
    final changeOfMember = {
      for (final change in changes)
        if (change.kind == OutboxKind.member) change.rowId: change,
    };
    final members = await (_database.select(
      _database.groupMembers,
    )..where((row) => row.groupId.equals(groupId))).get();
    return GroupDetails(
      group: _groupFrom(group, changes),
      members: [
        for (final row in members) _memberFrom(row, changeOfMember[row.id]),
      ]..sort(_byPlace),
      balances: group.isComplete
          ? await _balancesOf(group, [for (final row in members) row.id])
          : null,
    );
  }

  Future<GroupBalances?> _balancesOf(
    GroupRow group,
    List<String> memberIds,
  ) async {
    final currency = group.defaultCurrency;
    final ledgers = await _database.readLedgers(groupIds: {group.id});
    final balances = balancesFrom(
      ledgers[group.id]!,
      currency: currency,
      simplify: group.simplifyDebts,
    );
    return balances == null
        ? null
        : GroupBalances(
            nets: {
              for (final id in memberIds) id: Money(0, currency),
              ...balances.nets,
            },
            debts: balances.debts,
          );
  }

  Group _groupFrom(GroupRow row, List<OutboxRow> changes) {
    final rejected = [
      for (final change in changes)
        if (change.state == OutboxState.rejected) change.asRejected,
    ];
    return Group(
      id: row.id,
      name: row.name,
      type: row.type,
      currency: row.defaultCurrency,
      simplifyDebts: row.simplifyDebts,
      isNew: row.rev == null,
      isComplete: row.isComplete,
      waiting: changes.length - rejected.length,
      rejected: rejected,
    );
  }

  GroupMember _memberFrom(GroupMemberRow row, OutboxRow? change) => GroupMember(
    id: row.id,
    userId: row.userId,
    name: row.name,
    avatarPath: row.avatarPath,
    isMe: row.userId == _userId,
    isOwner: row.isOwner,
    hasLeft: row.hasLeft,
    isWaiting: change?.state == OutboxState.waiting,
    rejected: change?.state == OutboxState.rejected ? change!.asRejected : null,
  );

  static int _byPlace(GroupMember a, GroupMember b) {
    int placeOf(GroupMember member) => member.isMe
        ? 0
        : member.hasLeft
        ? 2
        : 1;
    final byPlace = placeOf(a) - placeOf(b);
    if (byPlace != 0) return byPlace;
    final byName = (a.name ?? '').toLowerCase().compareTo(
      (b.name ?? '').toLowerCase(),
    );
    return byName != 0 ? byName : a.id.compareTo(b.id);
  }

  static void _checkName(String typed, int maxLength) {
    if (lineProblemOf(typed, maxLength: maxLength) != null) {
      throw ArgumentError('This name cannot be saved');
    }
  }

  static void _checkType(GroupType type) {
    if (type == GroupType.direct) {
      throw ArgumentError('Only the server makes a hidden group');
    }
  }

  static void _checkCurrency(String code) {
    if (!currencyExponents.containsKey(code)) {
      throw ArgumentError('This is no currency of FairNex');
    }
  }
}

/// The groups of the person who uses this device. Null when nobody does.
@Riverpod(keepAlive: true)
GroupRepository? groupRepository(Ref ref) =>
    forCurrentPerson(ref, GroupRepository.new);
