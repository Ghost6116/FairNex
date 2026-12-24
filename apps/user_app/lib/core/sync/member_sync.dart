import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/grouped_sync.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_kind.dart';

/// The members of the groups. The own row of the person in a new group is never sent: the server makes it
/// together with the group.
class MemberSync extends GroupedSync<$GroupMembersTable, GroupMemberRow> {
  /// For the person with the id [_ownerId].
  const MemberSync(super.database, this._ownerId);

  final String _ownerId;

  @override
  OutboxKind get kind => OutboxKind.member;

  @override
  String get function => 'save_group_member';

  @override
  $GroupMembersTable get table => database.groupMembers;

  @override
  Future<Set<RowRef>> needsOf(String rowId) async => {
    if (await _member(rowId).getSingleOrNull() case final member?)
      (kind: OutboxKind.group, id: member.groupId),
  };

  @override
  Future<Json?> payloadOf(OutboxRow change) async {
    final member = await _member(change.rowId).getSingle();
    return {
      'group_id': member.groupId,
      'id': member.id,
      if (member.userId case final userId?)
        'user_id': userId
      else
        'placeholder_name': member.name,
    };
  }

  /// Never the answer to a change of a member: whoever saves one that has left adds them again.
  @override
  Future<void> markDeleted(String rowId) async {}

  @override
  List<Json> rowsIn(SyncPage page) => page.members;

  @override
  Future<void> save(String groupId, List<Json> rows) => database.batch(
    (batch) => batch.insertAllOnConflictUpdate(table, [
      for (final row in rows)
        GroupMembersCompanion.insert(
          id: row.id,
          rev: Value(row.rev),
          groupId: groupId,
          userId: Value(row.read('user_id')),
          name: Value(row.read('name')),
          avatarPath: Value(row.read('avatar_path')),
          isOwner: Value(row.read<String>('role') == 'owner'),
          hasLeft: Value(row['deleted_at'] != null),
        ),
    ]),
  );

  /// The member stays: others name them. Every page brings all members.
  @override
  Future<void> clearRow(String rowId) async {}

  /// After a restored backup, somebody who stayed for a waiting change can be missing on the server. They are
  /// sent like a new member.
  @override
  Future<void> afterLoad(String groupId) async {
    final missing =
        await (database.select(table)..where(
              (member) => member.groupId.equals(groupId) & member.rev.isNull(),
            ))
            .get();
    for (final member in missing) {
      if (await database.changeOf(kind, member.id) == null) {
        await database.noteChange(kind, member.id, groupId: groupId);
      }
    }
  }

  /// The own rows stay in the groups that stay: a group without the person makes no sense.
  @override
  Future<void> forget({required Set<String> except}) async {
    final own = await (database.select(
      table,
    )..where((member) => member.userId.equals(_ownerId))).get();
    await super.forget(
      except: {...except, for (final member in own) member.id},
    );
  }

  SimpleSelectStatement<$GroupMembersTable, GroupMemberRow> _member(
    String id,
  ) => database.select(table)..where((member) => member.id.equals(id));
}
