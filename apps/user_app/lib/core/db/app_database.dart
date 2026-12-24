import 'package:drift/drift.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:uuid/uuid.dart';

part 'app_database.g.dart';

/// The data of one person on this device.
@DriftDatabase(tables: [SyncState, Outbox, Profiles])
class AppDatabase extends _$AppDatabase {
  /// Works on [executor]. The app gets its databases from a `DatabaseStore`.
  AppDatabase(super.executor);

  /// Raise it with every change of the tables. The steps are in docs/ARCHITECTURE.md, "Local database".
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await into(syncState).insert(
        SyncStateCompanion.insert(deviceId: const Uuid().v4()),
        // If the app was stopped in here, this runs again at the next start.
        mode: InsertMode.insertOrIgnore,
      );
    },
    onUpgrade: (migrator, from, to) async {
      // `from` can be higher: a browser tab that still runs an older app meets the database of a newer
      // one. Without this error, drift would mark the new tables as old ones.
      throw StateError('No way from version $from to version $to');
    },
    beforeOpen: (details) => customStatement('PRAGMA foreign_keys = ON'),
  );

  /// Opens the database. Fails when that is not possible, when a table is damaged, or when the tables are not
  /// those of this app.
  Future<void> open() async {
    final row = await customSelect('PRAGMA user_version').getSingle();
    final version = row.read<int>('user_version');
    // All tabs of a browser share one connection. The first tab opened it, perhaps with an older app.
    if (version != schemaVersion) {
      throw StateError('Version $version is open instead of $schemaVersion');
    }
    // SQLite opens a damaged file without a word. It fails only when somebody reads the damaged place.
    for (final table in allTables) {
      await customSelect('SELECT * FROM "${table.actualTableName}" LIMIT 1')
          .get();
    }
  }
}
