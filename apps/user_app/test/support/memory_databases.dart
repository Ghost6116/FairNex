import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_store.dart';

/// Databases in the memory. What is in one is gone when it is closed.
class MemoryDatabases implements DatabaseStore {
  MemoryDatabases() {
    // Drift warns about two open databases of one app. In tests, every test has its own.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  /// What happened, for example `open ana-id`.
  final calls = <String>[];

  /// When set, a database opens only after it. With an error, it does not open at all.
  Future<void>? opening;

  @override
  AppDatabase open(String userId) {
    calls.add('open $userId');
    return _MemoryDatabase(
      DatabaseConnection(
        LazyDatabase(() async {
          await opening;
          return NativeDatabase.memory();
        }),
        // Otherwise a timer is left at the end of a widget test.
        closeStreamsSynchronously: true,
      ),
      onClose: () => calls.add('close $userId'),
    );
  }

  @override
  Future<void> delete(String userId) async => calls.add('delete $userId');
}

/// Databases that keep what is in them when they are closed, like files. Only [delete] empties them.
class KeptDatabases extends MemoryDatabases {
  final _files = <String, QueryExecutor>{};

  /// Whether the device has stored something for [userId].
  bool hasDataOf(String userId) => _files.containsKey(userId);

  @override
  AppDatabase open(String userId) {
    calls.add('open $userId');
    final file = _files[userId] ??= NativeDatabase.memory();
    return _MemoryDatabase(
      DatabaseConnection(
        LazyDatabase(() async {
          await opening;
          return file.interceptWith(_StaysOpen());
        }),
        closeStreamsSynchronously: true,
      ),
      onClose: () => calls.add('close $userId'),
    );
  }

  @override
  Future<void> delete(String userId) async {
    await super.delete(userId);
    await _files.remove(userId)?.close();
  }
}

class _StaysOpen extends QueryInterceptor {
  @override
  Future<void> close(QueryExecutor inner) async {}
}

class _MemoryDatabase extends AppDatabase {
  _MemoryDatabase(super.connection, {required this.onClose});

  final void Function() onClose;

  @override
  Future<void> close() {
    onClose();
    return super.close();
  }
}
