import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:uuid/uuid.dart';

/// Notes local changes for the sync. Repositories use it.
extension LocalChanges on AppDatabase {
  /// Notes that [changes] were made to the row [rowId] and have to be sent.
  ///
  /// Call it in the transaction that changes the row itself. Changes of the same row that still wait or were
  /// rejected go along with the new ones.
  Future<void> noteChange(
    OutboxKind kind,
    String rowId, {
    required Json changes,
  }) => transaction(() async {
    final before = await changeOf(kind, rowId);
    await into(outbox).insertOnConflictUpdate(
      OutboxCompanion.insert(
        kind: kind,
        rowId: rowId,
        // A new name for every change. So the answer to an older one never counts for this one.
        opId: const Uuid().v4(),
        seq: await nextSeq(),
        payload: jsonEncode({...?before?.fields, ...changes}),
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

  /// The number for the next change, [step] higher than the last one.
  Future<int> nextSeq({int step = 1}) async {
    final states = await update(syncState).writeReturning(
      SyncStateCompanion.custom(lastSeq: syncState.lastSeq + Constant(step)),
    );
    return states.single.lastSeq;
  }
}

extension ChangedFields on OutboxRow {
  /// The changed fields with their new values.
  Json get fields => jsonDecode(payload) as Json;
}
