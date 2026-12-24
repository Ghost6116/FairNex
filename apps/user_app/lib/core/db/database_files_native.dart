import 'dart:async';
import 'dart:io';

/// The database files of a phone, in the private folder of the app.
class DatabaseFiles {
  /// Looks for the files in [_folder].
  DatabaseFiles(this._folder);

  final Future<Directory> Function() _folder;

  /// By name: complete when everybody who has asked for the lock so far has released it.
  final _locks = <String, Future<void>>{};

  /// Waits until nobody else uses the database [name]. The caller then has it until it calls the result.
  ///
  /// Fails with a [TimeoutException] when that takes longer than [timeLimit].
  Future<void Function()> lock(
    String name, {
    required bool toDelete,
    required Duration timeLimit,
  }) async {
    final before = _locks[name] ?? Future.value();
    final released = Completer<void>();
    _locks[name] = released.future;
    try {
      await before.timeout(timeLimit);
    } on TimeoutException {
      // The next one still has to wait for those before.
      released.complete(before);
      rethrow;
    }
    return () {
      if (!released.isCompleted) released.complete();
    };
  }

  /// Deletes the database [name]. Only for the one who has the lock.
  Future<void> delete(String name) async {
    final folder = await _folder();
    // The database itself comes last. If the app is stopped in between, no journal is left that SQLite
    // would play into a new database with the same name.
    for (final ending in ['-journal', '-wal', '-shm', '']) {
      try {
        await File('${folder.path}/$name.sqlite$ending').delete();
      } on PathNotFoundException {
        // There is none.
      }
    }
  }
}
