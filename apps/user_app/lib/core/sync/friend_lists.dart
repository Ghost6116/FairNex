import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/sync/grouped_sync.dart';
import 'package:user_app/core/sync/sync_api.dart';

/// Takes over the friends and the open requests. They always come complete, and nothing in them is changed
/// without a connection.
extension FriendLists on AppDatabase {
  Future<void> replaceFriends(SyncOverview overview) async {
    await _replace(friends, {
      for (final row in overview.friends)
        FriendRow(
          id: row.id,
          userId: row.read('user_id'),
          name: row.read('name'),
          avatarPath: row.read('avatar_path'),
          directGroupId: row.read('direct_group_id'),
        ),
    });
    await _replace(friendRequests, {
      for (final row in overview.outgoingRequests)
        FriendRequestRow(
          id: row.id,
          isIncoming: false,
          email: row.read('email'),
          createdAt: row.readTime('created_at'),
        ),
      for (final row in overview.incomingRequests)
        FriendRequestRow(
          id: row.id,
          isIncoming: true,
          userId: row.read('user_id'),
          name: row.read('name'),
          avatarPath: row.read('avatar_path'),
          createdAt: row.readTime('created_at'),
        ),
    });
  }

  /// Usually nothing has changed. Then nothing is written, and no screen reads its lists again.
  Future<void> _replace<R extends Insertable<R>>(
    TableInfo<Table, R> table,
    Set<R> rows,
  ) async {
    final before = (await select(table).get()).toSet();
    if (before.length == rows.length && before.containsAll(rows)) return;
    await delete(table).go();
    await batch((batch) => batch.insertAll(table, rows));
  }
}
