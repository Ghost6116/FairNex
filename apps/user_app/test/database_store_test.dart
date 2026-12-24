import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_files_native.dart';
import 'package:user_app/core/db/database_store.dart';

const ana = '11111111-aaaa-4aaa-8aaa-111111111111';
const ben = '22222222-bbbb-4bbb-8bbb-222222222222';

/// With real files, like on a phone.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory folder;
  late DeviceDatabaseStore store;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('fairnex_db_test');
    addTearDown(() => folder.deleteSync(recursive: true));
    store = DeviceDatabaseStore(folder: () async => folder);
  });

  /// Only for the tests that wait for the limit. A busy computer can need longer than a short one.
  void giveUpAfter(Duration limit) => store = DeviceDatabaseStore(
    folder: () async => folder,
    deleteLimit: limit,
  );

  AppDatabase open(String userId) {
    final database = store.open(userId);
    addTearDown(database.close);
    return database;
  }

  List<String> files() =>
      [for (final file in folder.listSync()) file.uri.pathSegments.last]
        ..sort();

  Future<void> saveName(AppDatabase database, String name) => database
      .into(database.profiles)
      .insertOnConflictUpdate(
        ProfilesCompanion.insert(id: 'me', displayName: Value(name)),
      );

  Future<String?> nameIn(AppDatabase database) async {
    final profile = await database.select(database.profiles).getSingleOrNull();
    return profile?.displayName;
  }

  test('a database keeps its data when it is closed', () async {
    final first = open(ana);
    await saveName(first, 'Ana');
    await first.close();

    expect(await nameIn(open(ana)), 'Ana');
    expect(files(), ['fairnex_11111111_aaaa_4aaa_8aaa_111111111111.sqlite']);
  });

  test('two people on one device stay apart', () async {
    final anas = open(ana);
    final bens = open(ben);
    await saveName(anas, 'Ana');

    expect(await nameIn(bens), isNull);
    await saveName(bens, 'Ben');
    expect(await nameIn(anas), 'Ana');
    final ids = {
      for (final database in [anas, bens])
        (await database.select(database.syncState).getSingle()).deviceId,
    };
    expect(ids, hasLength(2));
  });

  test('deleting takes away one person and nobody else', () async {
    for (final userId in [ana, ben]) {
      final database = open(userId);
      await saveName(database, userId);
      await database.close();
    }

    await store.delete(ana);

    expect(files(), ['${databaseNameOf(ben)}.sqlite']);
    expect(await nameIn(open(ana)), isNull);
    expect(await nameIn(open(ben)), ben);
  });

  test('deleting also takes the journals of a crash along', () async {
    final database = '${databaseNameOf(ana)}.sqlite';
    for (final ending in ['', '-journal', '-wal', '-shm']) {
      File('${folder.path}/$database$ending').writeAsStringSync('Ana');
    }

    await store.delete(ana);

    expect(files(), isEmpty);
  });

  test('deleting what is not there is no problem', () async {
    await store.delete(ana);

    expect(files(), isEmpty);
  });

  test('deleting waits until the database is closed', () async {
    final database = open(ana);
    await saveName(database, 'Ana');
    var isDeleted = false;

    final deletion = store.delete(ana).then((_) => isDeleted = true);
    await saveName(database, 'Ana Maria');
    expect(isDeleted, isFalse);
    await database.close();
    await deletion;

    expect(files(), isEmpty);
  });

  test('deleting gives up when somebody keeps the database open', () async {
    giveUpAfter(const Duration(milliseconds: 200));
    final database = open(ana);
    await saveName(database, 'Ana');

    await expectLater(store.delete(ana), throwsA(isA<TimeoutException>()));
    // Nothing happens later either.
    await database.close();
    expect(await nameIn(open(ana)), 'Ana');
  });

  test('the next try after that works', () async {
    giveUpAfter(const Duration(seconds: 1));
    final database = open(ana);
    await saveName(database, 'Ana');
    await expectLater(store.delete(ana), throwsA(isA<TimeoutException>()));
    await database.close();

    await store.delete(ana);

    expect(files(), isEmpty);
  });

  test('opening waits until the old one is closed or deleted', () async {
    final old = open(ana);
    await saveName(old, 'Ana');

    final closing = old.close();
    final deletion = store.delete(ana);
    final name = nameIn(open(ana));

    await (closing, deletion).wait;
    expect(await name, isNull);
  });

  test('nothing can use a closed database', () async {
    final old = open(ana);
    final seen = <String?>[];
    old
        .select(old.profiles)
        .watchSingleOrNull()
        .listen((profile) => seen.add(profile?.displayName));
    await saveName(old, 'Ana');
    await pumpEventQueue();
    await old.close();
    seen.clear();

    final next = open(ana);
    await saveName(next, 'Ana Maria');
    await pumpEventQueue();

    expect(seen, isEmpty);
    await expectLater(nameIn(old), throwsStateError);
    await expectLater(saveName(old, 'Ben'), throwsStateError);
    expect(await nameIn(next), 'Ana Maria');
  });

  test('a half-finished change is undone when the database closes', () async {
    final old = open(ana);
    await saveName(old, 'Ana');
    final isHalfDone = Completer<void>();
    final change = old.transaction(() async {
      await saveName(old, 'half');
      isHalfDone.complete();
      await Completer<void>().future;
    });
    unawaited(change.then((_) {}, onError: (Object _) {}));
    await isHalfDone.future;

    await old.close();

    expect(await nameIn(open(ana)), 'Ana');
  });

  test(
    'a file that is no database is reported, and nothing is deleted',
    () async {
      final file = File('${folder.path}/${databaseNameOf(ana)}.sqlite')
        ..writeAsStringSync(
          'no database, but perhaps something important' * 100,
        );
      final before = file.readAsBytesSync();

      final database = store.open(ana);
      await expectLater(database.open(), throwsA(anything));
      await database.close();

      expect(file.readAsBytesSync(), before);
      // It is not in use any more, so signing out can delete it.
      await store.delete(ana);
      expect(files(), isEmpty);
    },
  );

  test('a database that never opened does not block the next one', () async {
    var isReachable = false;
    store = DeviceDatabaseStore(
      folder: () async =>
          isReachable ? folder : throw const FileSystemException('locked'),
    );

    // Drift also reports the error for the streams, which nobody uses here.
    await runZonedGuarded(() async {
      final database = store.open(ana);
      await expectLater(database.open(), throwsA(isA<FileSystemException>()));
      await expectLater(database.close(), throwsA(isA<FileSystemException>()));
    }, (error, _) => expect(error, isA<FileSystemException>()));
    isReachable = true;

    await saveName(open(ana), 'Ana');
  });

  // In a browser, opening can hang without an error.
  test('a database that hangs while it opens can be deleted', () async {
    final file = File('${folder.path}/${databaseNameOf(ana)}.sqlite')
      ..writeAsStringSync('Ana');
    var hangs = true;
    store = DeviceDatabaseStore(
      folder: () async => hangs ? await Completer<Never>().future : folder,
    );
    final database = store.open(ana);
    unawaited(database.open().then((_) {}, onError: (Object _) {}));
    await pumpEventQueue();
    hangs = false;

    // A sign-out does both at the same time.
    final deletion = store.delete(ana);
    await expectLater(database.close(), throwsA(isA<TimeoutException>()));
    await deletion;

    expect(file.existsSync(), isFalse);
  });

  test('many people one after the other', () async {
    for (var i = 0; i < 20; i++) {
      final database = store.open(ana);
      await saveName(database, 'Ana $i');
      unawaited(database.close());
      await store.delete(ana);
      expect(files(), isEmpty, reason: 'round $i');
    }
  });

  test('a browser must keep the data, also with two tabs', () {
    final executor = NativeDatabase.memory();
    addTearDown(executor.close);
    void check(
      WasmStorageImplementation storage,
      MissingBrowserFeature missing,
    ) => checkStorage(
      WasmDatabaseResult(DatabaseConnection(executor), storage, {missing}),
    );
    const unsafe = WasmStorageImplementation.unsafeIndexedDb;

    // Chrome.
    check(
      WasmStorageImplementation.sharedIndexedDb,
      MissingBrowserFeature.dedicatedWorkersInSharedWorkers,
    );
    // Without shared workers, the lock lets in only one tab.
    check(unsafe, MissingBrowserFeature.sharedWorkers);

    for (final (storage, missing) in const [
      (WasmStorageImplementation.inMemory, MissingBrowserFeature.indexedDb),
      // The shared worker did not load. In the next tab it can.
      (unsafe, MissingBrowserFeature.workerError),
    ]) {
      expect(() => check(storage, missing), throwsStateError);
    }
  });

  group('the lock', () {
    const limit = Duration(seconds: 5);

    void testLock(
      String name,
      void Function(FakeAsync async, DatabaseFiles files) body,
    ) => test(
      name,
      () => fakeAsync((async) => body(async, DatabaseFiles(() => fail('')))),
    );

    testLock('goes to one after the other', (async, files) {
      final order = <String>[];
      for (final name in ['first', 'second', 'third']) {
        files.lock('db', toDelete: false, timeLimit: limit).then((
          release,
        ) async {
          order.add(name);
          await Future<void>.delayed(const Duration(seconds: 1));
          order.add('$name is done');
          release();
        });
      }
      async.elapse(limit);

      expect(order, [
        for (final name in ['first', 'second', 'third']) ...[
          name,
          '$name is done',
        ],
      ]);
    });

    testLock('of one database does not hold up another', (async, files) {
      var hasLock = false;
      files.lock('db', toDelete: false, timeLimit: limit);
      files
          .lock('other', toDelete: false, timeLimit: limit)
          .then((_) => hasLock = true);
      async.flushMicrotasks();

      expect(hasLock, isTrue);
    });

    testLock('who gives up does not let the next one in', (async, files) {
      late void Function() release;
      Object? error;
      var hasLock = false;
      files
          .lock('db', toDelete: false, timeLimit: limit)
          .then((r) => release = r);
      files
          .lock('db', toDelete: true, timeLimit: limit)
          .then<void>((_) {}, onError: (Object e) => error = e);
      async.elapse(const Duration(seconds: 1));
      files
          .lock('db', toDelete: false, timeLimit: limit * 10)
          .then((_) => hasLock = true);

      async.elapse(limit * 2);
      expect(error, isA<TimeoutException>());
      expect(hasLock, isFalse);

      release();
      release(); // A second time changes nothing.
      async.flushMicrotasks();
      expect(hasLock, isTrue);
    });
  });
}
