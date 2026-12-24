import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_kind.dart';
import 'package:user_app/features/expenses/domain/day.dart';

/// A kind of thing that lies in a group and carries a number, with the rules that all of them share
/// (docs/decisions/0004-sync-and-write-path.md, "Rules for the app").
abstract class GroupedSync<T extends NumberedRows, R> implements SyncKind {
  const GroupedSync(this.database);

  @protected
  final AppDatabase database;

  @protected
  TableInfo<T, R> get table;

  /// Its rows in [page].
  @protected
  List<Json> rowsIn(SyncPage page);

  /// Saves [rows] of the server in the group [groupId]. They replace what is here.
  @protected
  Future<void> save(String groupId, List<Json> rows);

  /// Marks the row [rowId] as deleted, because somebody else has deleted it.
  @protected
  Future<void> markDeleted(String rowId);

  /// Whether the server has every row in [ids], as far as this device knows.
  Future<bool> areOnServer(Set<String> ids) async {
    final numbers = await _numbersOf(ids);
    return ids.every((id) => numbers[id] != null);
  }

  /// Takes over the rows of [page].
  Future<void> applyPage(String groupId, SyncPage page) async {
    final rows = {for (final row in rowsIn(page)) row.id: row};
    if (rows.isEmpty) return;
    final numbers = await _numbersOf(rows.keys);
    final changes =
        await (database.select(database.outbox)..where(
              (row) => row.kind.equalsValue(kind) & row.rowId.isIn(rows.keys),
            ))
            .get();
    final changed = {for (final change in changes) change.rowId};

    // The page can be older than an answer that another tab has got in the meantime.
    await save(groupId, [
      for (final MapEntry(key: id, value: row) in rows.entries)
        if (!changed.contains(id) && row.rev >= (numbers[id] ?? 0)) row,
    ]);
    // A change that waits keeps out the version of the server. But now the device knows that there is one.
    for (final id in changed) {
      await noteNumber(id, rows[id]!.rev);
    }
  }

  /// Called when the group [groupId] is completely loaded: what has no number now is not on the server.
  Future<void> afterLoad(String groupId) async {}

  @override
  Future<void> applyAnswer(OutboxRow change, SyncAnswer answer) async {
    if (answer.result == SyncResult.gone) await markDeleted(change.rowId);
    await noteNumber(change.rowId, answer.rev!);
    // One less than the number: the row can be the work of somebody else and has to come again.
    final cursor = answer.rev! - 1;
    await (database.update(database.groups)..where(
          (group) =>
              group.id.equals(change.groupId!) &
              group.cursor.isBiggerThanValue(cursor),
        ))
        .write(GroupsCompanion(cursor: Value(cursor)));
  }

  @override
  Future<void> discard(OutboxRow change) async {
    if (!await areOnServer({change.rowId})) return deleteRow(change.rowId);
    await clearRow(change.rowId);
    // The version of the server may have been kept out, on any page.
    await (database.update(
      database.groups,
    )..where((group) => group.id.equals(change.groupId!))).write(
      const GroupsCompanion(cursor: Value(0), isComplete: Value(false)),
    );
  }

  /// Removes the discarded version of a row that the server has, until the group is loaded again.
  @protected
  Future<void> clearRow(String rowId) => deleteRow(rowId);

  @override
  Future<void> forget({required Set<String> except}) async {
    await (database.delete(table)..where((row) => row.id.isNotIn(except))).go();
    await database
        .update(table)
        .write(const RawValuesInsertable({'rev': Constant<int>(null)}));
  }

  @protected
  Future<void> deleteRow(String rowId) =>
      (database.delete(table)..where((row) => row.id.equals(rowId))).go();

  /// Notes that the row [rowId] has the number [rev] at the server. A number never goes down.
  @protected
  Future<void> noteNumber(String rowId, int rev) =>
      (database.update(table)..where(
            (row) =>
                row.id.equals(rowId) &
                (row.rev.isNull() | row.rev.isSmallerThanValue(rev)),
          ))
          .write(RawValuesInsertable({'rev': Constant(rev)}));

  Future<Map<String, int?>> _numbersOf(Iterable<String> ids) async {
    final id = table.asDslTable.id;
    final rev = table.asDslTable.rev;
    final rows =
        await (database.selectOnly(table)
              ..addColumns([id, rev])
              ..where(id.isIn(ids)))
            .get();
    return {for (final row in rows) row.read(id)!: row.read(rev)};
  }
}

/// Reads the values of a row from the server. A wrong form is an unknown answer.
extension PulledRow on Json {
  String get id => read('id');
  int get rev => read('rev');

  T read<T>(String key) => switch (this[key]) {
    final T value => value,
    _ => throw const SyncFailure.unknownAnswer(),
  };

  E readName<E extends Enum>(String key, List<E> values) =>
      values.asNameMap()[read<String>(key)] ??
      (throw const SyncFailure.unknownAnswer());

  List<Json> readRows(String key) => _readAll(key);

  List<String> readTexts(String key) => _readAll(key);

  List<T> _readAll<T>(String key) => [
    for (final value in read<List<Object?>>(key))
      if (value is T) value else throw const SyncFailure.unknownAnswer(),
  ];

  /// A day in the form in which the tables keep it.
  String readDay(String key) =>
      Day.tryParse(read(key))?.toString() ??
      (throw const SyncFailure.unknownAnswer());

  DateTime readTime(String key) =>
      DateTime.tryParse(read(key)) ?? (throw const SyncFailure.unknownAnswer());
}
