import 'dart:io' show Directory;

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_files_native.dart'
    if (dart.library.js_interop) 'package:user_app/core/db/database_files_web.dart';

/// The databases on this device: one for each person who has signed in here.
abstract interface class DatabaseStore {
  /// Opens the database of [userId]. It can be used at once: the first query waits until it is open.
  ///
  /// Whoever opens it also closes it.
  AppDatabase open(String userId);

  /// Deletes the database of [userId] with everything in it.
  ///
  /// It waits until nobody uses it any more, also in other browser tabs. If that takes too long, it fails,
  /// and nothing is deleted later behind the back of the person.
  Future<void> delete(String userId);
}

/// The name of the database of [userId].
String databaseNameOf(String userId) =>
    'fairnex_${userId.replaceAll('-', '_')}';

/// The real databases: files on a phone, the storage of the browser on the web.
class DeviceDatabaseStore implements DatabaseStore {
  /// Tests pass another [folder] and a shorter [deleteLimit].
  DeviceDatabaseStore({
    Future<Directory> Function() folder = getApplicationSupportDirectory,
    this.deleteLimit = const Duration(seconds: 5),
  }) : _folder = folder,
       _files = DatabaseFiles(folder);

  /// How long opening may take before the app gives up.
  static const openLimit = Duration(seconds: 15);

  /// How long [delete] waits for others, and then how long the deletion may take.
  ///
  /// Whoever signs out, or signs in again after that, waits for it. So it is short.
  final Duration deleteLimit;

  final Future<Directory> Function() _folder;
  final DatabaseFiles _files;

  @override
  AppDatabase open(String userId) {
    final name = databaseNameOf(userId);
    final lock = _files.lock(name, toDelete: false, timeLimit: openLimit);
    return _LockedDatabase(
      DatabaseConnection.delayed(lock.then((_) => _connect(name, _folder))),
      lock,
    );
  }

  @override
  Future<void> delete(String userId) async {
    final name = databaseNameOf(userId);
    final release = await _files.lock(
      name,
      toDelete: true,
      timeLimit: deleteLimit,
    );
    // A browser may finish a deletion after the time limit. Until then nobody can open the database: the
    // deletion would hit the new data in it.
    await _files.delete(name).whenComplete(release).timeout(deleteLimit);
  }
}

/// The one place that opens a database, on every platform.
DatabaseConnection _connect(String name, Future<Directory> Function() folder) =>
    driftDatabase(
      name: name,
      native: DriftNativeOptions(
        databaseDirectory: folder,
        // For large sorts. By default they would go to another folder.
        tempDirectoryPath: () async => (await folder()).path,
      ),
      web: DriftWebOptions(
        // Both files lie in web/ and must fit the packages: scripts/check_web_db_files.sh.
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
        onResult: checkStorage,
      ),
    );

/// Fails when a browser could lose data. Drift itself would go on.
@visibleForTesting
void checkStorage(WasmDatabaseResult result) {
  final isSafe = switch (result.chosenImplementation) {
    // Everything would be lost with the tab, and data that is already there would seem to be gone.
    WasmStorageImplementation.inMemory => false,
    // Two tabs would overwrite each other's changes. The lock prevents that where no tab can have a shared
    // worker. Here it did not load, perhaps because of a bad network, and in the next tab it can.
    WasmStorageImplementation.unsafeIndexedDb =>
      result.missingFeatures.contains(MissingBrowserFeature.sharedWorkers),
    _ => true,
  };
  if (!isSafe) throw StateError('This browser cannot keep a database now');
}

/// Releases its lock when it is closed, also when it never opened.
class _LockedDatabase extends AppDatabase {
  _LockedDatabase(super.connection, this._lock);

  /// How long closing waits for a database that has not opened yet. It is shorter than the first try of a
  /// sign-out to delete it.
  static const _closeLimit = Duration(seconds: 2);

  final Future<void Function()> _lock;
  var _hasOpened = false;

  @override
  Future<void> open() async {
    await super.open();
    _hasOpened = true;
  }

  @override
  Future<void> close() async {
    try {
      final closing = super.close();
      // Drift opens it to the end before it closes it, and in a browser opening can hang for ever. The lock
      // would then keep the data from being deleted.
      await (_hasOpened ? closing : closing.timeout(_closeLimit));
    } finally {
      final release = await _lock;
      release();
    }
  }
}
