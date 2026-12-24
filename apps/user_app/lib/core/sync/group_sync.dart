import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/grouped_sync.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_kind.dart';
import 'package:user_app/features/groups/domain/group_type.dart';

/// How far a group is loaded: up to the number [cursor], and whether that was everything.
typedef LoadState = ({int cursor, bool isComplete});

/// The groups. The row of a group in the outbox holds only the changed fields, like that of the profile.
class GroupSync extends GroupedSync<$GroupsTable, GroupRow> {
  /// For the person with the id [_ownerId].
  const GroupSync(super.database, this._ownerId);

  final String _ownerId;

  @override
  OutboxKind get kind => OutboxKind.group;

  @override
  String get function => 'save_group';

  @override
  $GroupsTable get table => database.groups;

  /// Everything that a person can set in a [group].
  static Json fieldsOf(GroupRow group) => {
    'name': group.name,
    'type': group.type.name,
    'default_currency': group.defaultCurrency,
    'simplify_debts': group.simplifyDebts,
  };

  @override
  Future<Set<RowRef>> needsOf(String rowId) async => const {};

  @override
  Future<Json?> payloadOf(OutboxRow change) async {
    final group = await _group(change.rowId).getSingle();
    // After a restored backup, the group has to be loaded first. Without its number, everything in it would go
    // out and undo what others have changed.
    if (group.rev == null && !group.isComplete) return null;
    return {
      'id': group.id,
      ...group.rev == null ? fieldsOf(group) : change.fields,
    };
  }

  @override
  Future<void> applyAnswer(OutboxRow change, SyncAnswer answer) async {
    await super.applyAnswer(change, answer);
    // The server has made the person a member together with the group.
    await (database.update(database.groupMembers)..where(
          (member) =>
              member.groupId.equals(change.rowId) &
              member.userId.equals(_ownerId) &
              member.rev.isNull(),
        ))
        .write(const GroupMembersCompanion(rev: Value(1)));
  }

  /// Never the answer to a change of a group: `not_a_member` says that it is gone.
  @override
  Future<void> markDeleted(String rowId) async {}

  @override
  List<Json> rowsIn(SyncPage page) => [page.group];

  @override
  Future<void> save(String groupId, List<Json> rows) async {
    for (final row in rows) {
      await database
          .into(table)
          .insertOnConflictUpdate(
            GroupsCompanion.insert(
              id: row.id,
              rev: Value(row.rev),
              name: Value(row.read('name')),
              type: row.readName('type', GroupType.values),
              defaultCurrency: row.read('default_currency'),
              simplifyDebts: Value(row.read('simplify_debts')),
              createdBy: row.read('created_by'),
              createdAt: row.readTime('created_at'),
              updatedAt: row.readTime('updated_at'),
            ),
          );
    }
  }

  /// The group stays: everything in it would go too. Every page brings it.
  @override
  Future<void> clearRow(String rowId) async {}

  @override
  Future<void> forget({required Set<String> except}) async {
    await super.forget(except: except);
    await database
        .update(table)
        .write(
          const GroupsCompanion(cursor: Value(0), isComplete: Value(false)),
        );
  }

  /// How far the group [groupId] is loaded.
  Future<LoadState> loadStateOf(String groupId) async {
    final group = await _group(groupId).getSingleOrNull();
    return (cursor: group?.cursor ?? 0, isComplete: group?.isComplete ?? false);
  }

  /// Notes that [page] is loaded, the next one after the cursor of the group [groupId].
  Future<void> moveCursor(String groupId, SyncPage page) =>
      (database.update(
        table,
      )..where((group) => group.id.equals(groupId))).write(
        GroupsCompanion(
          cursor: Value(page.nextAfter),
          isComplete: Value(!page.hasMore),
        ),
      );

  /// The groups that the server has, as far as this device knows.
  Future<Set<String>> idsOnServer() async {
    final rows =
        await (database.selectOnly(table)
              ..addColumns([table.id])
              ..where(table.rev.isNotNull()))
            .get();
    return {for (final row in rows) row.read(table.id)!};
  }

  /// Removes the group [groupId] with everything in it, because the server does not have it any more, or not
  /// for this person. Notes how many changes are lost.
  Future<void> removeGone(String groupId) async {
    final lost = await (database.delete(
      database.outbox,
    )..where((change) => change.groupId.equals(groupId))).go();
    if (lost > 0) {
      final name = await _nameOf(groupId);
      await database
          .into(database.lostChanges)
          .insert(
            LostChangesCompanion.insert(
              groupId: groupId,
              name: Value(name),
              changes: lost,
            ),
            onConflict: DoUpdate(
              (old) => LostChangesCompanion.custom(
                name: Constant(name),
                changes: old.changes + Constant(lost),
              ),
            ),
          );
    }
    await deleteRow(groupId);
  }

  /// Takes care of the groups that have no number and are not among the [listed] ones of the server.
  ///
  /// Usually such a group is new, and its change waits. After a restored backup it can also be one that stayed
  /// for a waiting change. It is sent like a new one then. A hidden group cannot be sent.
  Future<void> prepareUnlisted(Iterable<String> listed) async {
    final groups = await (database.select(
      table,
    )..where((group) => group.rev.isNull() & group.id.isNotIn(listed))).get();
    for (final group in groups) {
      if (group.type == GroupType.direct) {
        await removeGone(group.id);
        continue;
      }
      if (await database.changeOf(kind, group.id) == null) {
        await database.noteChange(
          kind,
          group.id,
          groupId: group.id,
          changes: fieldsOf(group),
        );
      }
      // The server has nothing more of it.
      await (database.update(table)..where((row) => row.id.equals(group.id)))
          .write(const GroupsCompanion(isComplete: Value(true)));
    }
  }

  /// Notes which of the [listed] groups of the server are not here yet.
  Future<void> noteMissing(Set<String> listed) async {
    final missing = database.missingGroups;
    await (database.delete(
      missing,
    )..where((row) => row.groupId.isNotIn(listed))).go();
    final known = {
      for (final row in await database.select(table).get()) row.id,
      for (final row in await database.select(missing).get()) row.groupId,
    };
    for (final id in listed.difference(known)) {
      await database
          .into(missing)
          .insert(MissingGroupsCompanion.insert(groupId: id));
    }
  }

  /// Notes that this app cannot read the group [groupId]. One that was loaded before keeps its old state.
  Future<void> noteUnreadable(String groupId) => database.transaction(() async {
    if ((await loadStateOf(groupId)).isComplete) return;
    await database
        .into(database.missingGroups)
        .insertOnConflictUpdate(
          MissingGroupRow(groupId: groupId, isUnreadable: true),
        );
  });

  /// Notes that a part of the group [groupId] is here, or that it is gone.
  Future<void> noteFound(String groupId) => (database.delete(
    database.missingGroups,
  )..where((row) => row.groupId.equals(groupId))).go();

  /// The name of a group, or of the other person in a hidden one.
  Future<String?> _nameOf(String groupId) async {
    final group = await _group(groupId).getSingleOrNull();
    if (group == null || group.type != GroupType.direct) return group?.name;
    final friend =
        await (database.select(database.groupMembers)..where(
              (member) =>
                  member.groupId.equals(groupId) &
                  member.userId.equals(_ownerId).not(),
            ))
            .getSingleOrNull();
    return friend?.name;
  }

  SimpleSelectStatement<$GroupsTable, GroupRow> _group(String groupId) =>
      database.select(table)..where((group) => group.id.equals(groupId));
}
