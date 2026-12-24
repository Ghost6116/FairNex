import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/sync_api.dart';

/// Names a row that can be changed, such as a certain group.
typedef RowRef = ({OutboxKind kind, String id});

/// What the sync has to know about one kind of thing, such as the profile. The kinds in a group share a
/// `GroupedSync`.
///
/// The engine calls every method in a transaction of the local database, and it takes care of the outbox.
abstract interface class SyncKind {
  OutboxKind get kind;

  /// The database function that saves it.
  String get function;

  /// The rows that the row [rowId] names. Its change waits until the server has all of them, and it goes when
  /// one that the server never had is discarded.
  Future<Set<RowRef>> needsOf(String rowId);

  /// What to send for [change]. Null: it has to wait.
  Future<Json?> payloadOf(OutboxRow change);

  /// Takes over the [answer] to [change]: the number of the row, and when it is gone, that it is deleted.
  Future<void> applyAnswer(OutboxRow change, SyncAnswer answer);

  /// Undoes [change], which the person gives up. A sync follows, but without a connection perhaps much later.
  Future<void> discard(OutboxRow change);

  /// Deletes all rows, because the server has gone back to a backup. Those in [except] have a local change, or
  /// such a change needs them. They stay, but not their numbers. A complete load follows.
  Future<void> forget({required Set<String> except});
}
