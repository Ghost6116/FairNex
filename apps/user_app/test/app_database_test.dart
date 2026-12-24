import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory folder;

  /// Opens the app on [name]. With [isOpenAlready], another tab of a browser has done the start.
  AppDatabase openApp({String name = 'ana', bool isOpenAlready = false}) {
    final database = AppDatabase(
      NativeDatabase(
        File('${folder.path}/$name.sqlite'),
        enableMigrations: !isOpenAlready,
      ),
    );
    addTearDown(database.close);
    return database;
  }

  /// Makes a database and closes it again. Drift reads [version] at the next start.
  Future<void> makeDatabase({required int version}) async {
    final database = openApp();
    await database.open();
    await database.customStatement('PRAGMA user_version = $version');
    await database.close();
  }

  Future<int> storedVersion() async {
    final row = await openApp(isOpenAlready: true)
        .customSelect('PRAGMA user_version')
        .getSingle();
    return row.read('user_version');
  }

  Future<SyncStateRow> syncStateOf(AppDatabase database) =>
      database.select(database.syncState).getSingle();

  setUp(() {
    folder = Directory.systemTemp.createTempSync('fairnex_db_test');
    addTearDown(() => folder.deleteSync(recursive: true));
  });

  test('a new database gets a random device id and keeps it', () async {
    final database = openApp();
    final first = await syncStateOf(database);
    await database.close();
    final again = await syncStateOf(openApp());
    final other = await syncStateOf(openApp(name: 'ben'));

    expect(
      first.deviceId,
      matches(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'),
      ),
    );
    expect((first.lastSeq, first.epoch), (0, null));
    expect(again, first);
    expect(other.deviceId, isNot(first.deviceId));
  });

  test('there is never a second device id', () async {
    final database = openApp();
    await database.open();

    for (final row in const [1, 2]) {
      await expectLater(
        database
            .into(database.syncState)
            .insert(
              SyncStateCompanion.insert(
                onlyRow: Value(row),
                deviceId: 'another',
              ),
            ),
        throwsA(isA<SqliteException>()),
        reason: 'row $row',
      );
    }
  });

  test('a start that was stopped halfway is no problem', () async {
    // The tables are there, but drift has not noted the version yet.
    await makeDatabase(version: 0);
    final before = await syncStateOf(openApp(isOpenAlready: true));

    final database = openApp();
    await database.open();

    expect(await syncStateOf(database), before);
    expect(await storedVersion(), database.schemaVersion);
  });

  test('a damaged table is found at the start', () async {
    final names = [
      for (final table in openApp().allTables) table.actualTableName,
    ];
    for (final name in names) {
      final database = openApp(name: name);
      await database.open();
      final place = await database
          .customSelect(
            'SELECT rootpage, page_size FROM sqlite_master, pragma_page_size '
            "WHERE name = '$name'",
          )
          .getSingle();
      await database.close();
      final size = place.read<int>('page_size');
      File('${folder.path}/$name.sqlite').openSync(mode: FileMode.append)
        ..setPositionSync((place.read<int>('rootpage') - 1) * size)
        ..writeFromSync(List.filled(size, 0xAB))
        ..closeSync();

      await expectLater(
        openApp(name: name).open(),
        throwsA(isA<SqliteException>()),
        reason: name,
      );
    }
  });

  test('foreign keys are checked', () async {
    final row = await openApp().customSelect('PRAGMA foreign_keys').getSingle();

    expect(row.data.values.single, 1);
  });

  test('a changed thing waits only once', () async {
    final database = openApp();
    OutboxCompanion change(String opId, int seq) => OutboxCompanion.insert(
      kind: OutboxKind.profile,
      rowId: 'ana-id',
      opId: opId,
      seq: seq,
      payload: '{}',
      state: OutboxState.waiting,
    );

    await database.into(database.outbox).insert(change('first', 1));
    await database
        .into(database.outbox)
        .insertOnConflictUpdate(change('second', 2));

    final row = await database.select(database.outbox).getSingle();
    expect((row.opId, row.seq), ('second', 2));
    await expectLater(
      database.into(database.outbox).insert(change('third', 3)),
      throwsA(isA<SqliteException>()),
    );
  });

  test('an older app leaves the database of a newer one alone', () async {
    const newer = 1000;
    await makeDatabase(version: newer);

    await expectLater(openApp().open(), throwsStateError);

    expect(await storedVersion(), newer);
  });

  test('an app does not use the tables of another version', () async {
    await makeDatabase(version: 1000);

    // Nothing calls onUpgrade here, because the other tab has opened the database.
    await expectLater(openApp(isOpenAlready: true).open(), throwsStateError);
  });
}
