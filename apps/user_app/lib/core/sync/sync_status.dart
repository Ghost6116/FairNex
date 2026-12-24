import 'package:flutter/foundation.dart';
import 'package:user_app/core/db/tables.dart';

/// What the sync is doing.
enum SyncPhase {
  /// Everything is sent and loaded, except for what the server has rejected.
  upToDate,

  /// It is sending and loading, or about to.
  syncing,

  /// The server did not answer. The app tries again by itself.
  offline,

  /// The server answers but cannot do everything right now, for example because of the limit of the day. The
  /// app tries again by itself.
  delayed,

  /// The server does not know the person any more. Changes stay on the device until they sign in again.
  signInAgain,

  /// The account is disabled. Changes stay on the device.
  accountDisabled,
}

/// How many changes the server does not have: those that still wait, and those that it does not accept.
typedef UnsentChanges = ({int waiting, int rejected});

/// What the screens show about the sync.
@immutable
class SyncStatus {
  const SyncStatus({
    this.phase = SyncPhase.syncing,
    this.waiting = 0,
    this.rejected = const [],
    this.lastSync,
  });

  final SyncPhase phase;

  /// How many changes the server does not have yet, without the rejected ones.
  final int waiting;

  /// The changes that the server does not accept. The person decides what happens with them.
  final List<RejectedChange> rejected;

  /// When everything was last sent and loaded. Null: not since the app was started.
  final DateTime? lastSync;

  /// What a sign-out would lose right now.
  UnsentChanges get unsent => (waiting: waiting, rejected: rejected.length);

  @override
  bool operator ==(Object other) =>
      other is SyncStatus &&
      other.phase == phase &&
      other.waiting == waiting &&
      listEquals(other.rejected, rejected) &&
      other.lastSync == lastSync;

  @override
  int get hashCode =>
      Object.hash(phase, waiting, Object.hashAll(rejected), lastSync);
}

/// A change that is "Not saved for the others".
@immutable
class RejectedChange {
  const RejectedChange(this.kind, this.rowId, this.error);

  final OutboxKind kind;

  /// The id of the changed row.
  final String rowId;

  /// The key of the server, for example `invalid_payload`, or the code of an error without a key.
  final String error;

  @override
  bool operator ==(Object other) =>
      other is RejectedChange &&
      other.kind == kind &&
      other.rowId == rowId &&
      other.error == error;

  @override
  int get hashCode => Object.hash(kind, rowId, error);
}
