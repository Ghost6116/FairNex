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

class _MemoryDatabase extends AppDatabase {
  _MemoryDatabase(super.connection, {required this.onClose});

  final void Function() onClose;

  @override
  Future<void> close() {
    onClose();
    return super.close();
  }
}
