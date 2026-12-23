import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/sync_api.dart';

/// What the sync has to know about one kind of thing, such as the profile.
///
/// The engine calls every method in a transaction of the local database, and it takes care of the outbox.
abstract interface class SyncKind {
  OutboxKind get kind;

  /// The database function that saves it.
  String get function;

  /// What to send for [change]. Null: it has to wait, because the server does not have something that it
  /// refers to.
  Future<Json?> payloadOf(OutboxRow change);

  /// Takes over a [row] from the server. The engine never calls it while a local change of that row waits or
  /// was rejected.
  Future<void> applyPulled(Json row);

  /// Takes over the [answer] to [change]: the number of the row, and when it is gone, that it is deleted.
  Future<void> applyAnswer(OutboxRow change, SyncAnswer answer);

  /// Undoes the change of the row [rowId] that the server has rejected. A sync follows, but without a
  /// connection perhaps much later.
  Future<void> discard(String rowId);

  /// Deletes all rows, because the server has gone back to a backup. Those in [except] have a local change and
  /// stay, but not their numbers. A complete load follows.
  Future<void> forget({required Set<String> except});
}
