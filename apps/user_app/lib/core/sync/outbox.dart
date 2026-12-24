import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:uuid/uuid.dart';

/// Notes local changes for the sync. Repositories use it.
extension LocalChanges on AppDatabase {
  /// Notes that [changes] were made to the row [rowId] and have to be sent.
  ///
  /// Call it in the transaction that changes the row itself. Changes of the same row that still wait or were
  /// rejected go along with the new ones. But those that went out already and have no answer yet stay a request
  /// of their own: sent under a new name, they would take back what somebody else has saved since.
  ///
  /// A row in a group needs the [groupId], also the group itself. A thing that is always sent as a whole has no
  /// [changes].
  Future<void> noteChange(
    OutboxKind kind,
    String rowId, {
    String? groupId,
    Json changes = const {},
  }) => transaction(() async {
    final before = await changeOf(kind, rowId);
    final payload = before?._payloadWith(changes) ?? changes;
    // The same again as in the request without an answer.
    if (before?.sentOpId != null && payload.isEmpty) return;
    await into(outbox).insertOnConflictUpdate(
      OutboxCompanion.insert(
        kind: kind,
        rowId: rowId,
        groupId: Value(groupId),
        // A new name for every change. So the answer to an older one never counts for this one.
        opId: const Uuid().v4(),
        seq: await nextSeq(),
        payload: jsonEncode(payload),
        tries: const Value(0),
        lastError: const Value(null),
        state: OutboxState.waiting,
      ),
    );
  });

  /// The change of the row [rowId] that the server does not have yet, or null.
  Future<OutboxRow?> changeOf(OutboxKind kind, String rowId) =>
      (select(outbox)..where(
            (row) => row.kind.equalsValue(kind) & row.rowId.equals(rowId),
          ))
          .getSingleOrNull();

  /// The number for the next change.
  Future<int> nextSeq() => _raiseSeq(1);

  /// A number for the next change after the server has seen a higher one from this device. Nobody makes a
  /// million changes on one device, so one jump is enough, however old the backup is that this copy of the
  /// data comes from.
  ///
  /// When that did not help, the data of a browser was copied, and the copy uses the same device id. Then this
  /// device has to work [asNewDevice].
  Future<int> jumpAhead({required bool asNewDevice}) => transaction(() async {
    if (asNewDevice) {
      await update(syncState)
          .write(SyncStateCompanion(deviceId: Value(const Uuid().v4())));
    }
    return _raiseSeq(1000000);
  });

  Future<int> _raiseSeq(int step) async {
    final states = await update(syncState).writeReturning(
      SyncStateCompanion.custom(lastSeq: syncState.lastSeq + Constant(step)),
    );
    return states.single.lastSeq;
  }
}

extension ChangedFields on OutboxRow {
  /// All changed fields with their new values, also those in the request without an answer.
  Json get fields => {...?_sentFields, ...jsonDecode(payload) as Json};

  Json? get _sentFields => switch (sentPayload) {
    null => null,
    final sent => (jsonDecode(sent) as Json)..remove('id'),
  };

  /// The payload when [changes] come to this change.
  Json _payloadWith(Json changes) {
    final fields = this.fields;
    if (sentOpId == null) return {...fields, ...changes};
    return {
      if (opId != sentOpId) ...jsonDecode(payload) as Json,
      for (final MapEntry(:key, :value) in changes.entries)
        if (!fields.containsKey(key) || value != fields[key]) key: value,
    };
  }

  /// What the screens get when the server does not accept the change.
  RejectedChange get asRejected => RejectedChange(kind, rowId, lastError ?? '');
}
