import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

// The folder in which drift keeps its databases.
// ignore: implementation_imports
import 'package:drift/src/web/wasm_setup/shared.dart' show driftOpfsRoot;
import 'package:web/web.dart';

/// The databases in the storage of a browser. All tabs share them.
class DatabaseFiles {
  /// A browser has no folder.
  DatabaseFiles(Object _);

  /// Waits until nobody else uses the database [name]. The caller then has it until it calls the result.
  ///
  /// Several tabs can use a database together, but whoever wants [toDelete] it needs it alone. It is a
  /// lock of the browser, which also releases it when a tab is closed.
  /// Fails with a [TimeoutException] when it takes longer than [timeLimit].
  Future<void Function()> lock(
    String name, {
    required bool toDelete,
    required Duration timeLimit,
  }) {
    final navigator = window.navigator;
    // Only pages from https or from this computer have locks.
    if (!navigator.has('locks')) return Future.value(() {});

    final granted = Completer<void Function()>();
    final released = Completer<void>();
    // Some browsers on phones have no shared workers. Two tabs would then overwrite each other's changes.
    final isAlone = toDelete || !globalContext.has('SharedWorker');
    final waiting = AbortController();
    final timer = Timer(timeLimit, () => waiting.abort());

    JSPromise<JSAny?> onGranted(Lock? _) {
      timer.cancel();
      granted.complete(() {
        if (!released.isCompleted) released.complete();
      });
      return released.future.toJS;
    }

    navigator.locks
        .request(
          name,
          LockOptions(
            mode: isAlone ? 'exclusive' : 'shared',
            signal: waiting.signal,
          ),
          onGranted.toJS,
        )
        .toDart
        .then(
          (_) {},
          onError: (Object _) {
            timer.cancel();
            if (granted.isCompleted) return;
            granted.completeError(
              TimeoutException('The database is in use', timeLimit),
              StackTrace.current,
            );
          },
        );
    return granted.future;
  }

  /// Deletes the database [name]. Only for the one who has the lock.
  ///
  /// It does not use drift's own way: that one needs a worker, which may be out of reach without a
  /// connection, and it hides when a file could not be deleted.
  Future<void> delete(String name) async {
    await _deleteFromIndexedDb(name);
    await _deleteFromFiles(name);
  }

  /// Where Chrome, Edge and Safari have it.
  static Future<void> _deleteFromIndexedDb(String name) {
    final deleted = Completer<void>();
    // There is no error when the database does not exist. When the browser says "blocked", the worker is
    // still closing it: the deletion follows, so there is nothing to do.
    window.indexedDB.deleteDatabase(name)
      ..onsuccess = ((Event _) => deleted.complete()).toJS
      ..onerror = ((Event _) => deleted.completeError(
        StateError('The browser did not delete the database'),
      )).toJS;
    return deleted.future;
  }

  /// Where Firefox has it.
  static Future<void> _deleteFromFiles(String name) async {
    try {
      final root = await window.navigator.storage.getDirectory().toDart;
      final folder = await root.getDirectoryHandle(driftOpfsRoot).toDart;
      await _removeWhenFree(folder, name);
    } catch (error) {
      if (!_isError(error, 'NotFoundError')) rethrow;
    }
  }

  /// Tries again for a moment while the worker is still closing the files.
  static Future<void> _removeWhenFree(
    FileSystemDirectoryHandle folder,
    String name,
  ) async {
    for (var triesLeft = 20; ; triesLeft--) {
      try {
        await folder
            .removeEntry(name, FileSystemRemoveOptions(recursive: true))
            .toDart;
        return;
      } catch (error) {
        final isInUse = _isError(error, 'NoModificationAllowedError');
        if (!isInUse || triesLeft == 0) rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  static bool _isError(Object error, String name) {
    final jsError = error as JSAny?;
    return jsError.isA<DOMException>() &&
        (jsError! as DOMException).name == name;
  }
}
