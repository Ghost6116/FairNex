import 'package:drift/drift.dart';
import 'package:drift/internal/versioned_schema.dart' show VersionedSchema;
import 'package:expense_core/expense_core.dart' show SplitMethod;
import 'package:user_app/core/db/app_database.steps.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/features/groups/domain/group_type.dart';
import 'package:user_app/features/settle_up/domain/payment_method.dart';
import 'package:uuid/uuid.dart';

part 'app_database.g.dart';

/// The data of one person on this device.
@DriftDatabase(
  tables: [
    SyncState,
    Outbox,
    Profiles,
    Groups,
    MissingGroups,
    GroupMembers,
    Expenses,
    ExpensePayers,
    ExpenseSplits,
    ExpenseItems,
    ExpenseItemMembers,
    Settlements,
    Friends,
    FriendRequests,
    LostChanges,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Works on [executor]. The app gets its databases from a `DatabaseStore`.
  AppDatabase(super.executor);

  /// Raise it with every change of the tables. The steps are in docs/ARCHITECTURE.md, "Local database".
  @override
  int get schemaVersion => 2;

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
    // One transaction, so that an app that is stopped in here starts again from the old tables.
    //
    // `from` can be higher than `to`: a browser tab that still runs an older app meets the database of a newer
    // one. Drift fails then, and that is right.
    onUpgrade: (migrator, from, to) => transaction(
      () => VersionedSchema.runMigrationSteps(
        migrator: migrator,
        from: from,
        to: to,
        steps: migrationSteps(from1To2: _addGroups),
      ),
    ),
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

  static Future<void> _addGroups(Migrator migrator, Schema2 tables) async {
    for (final column in [
      tables.outbox.groupId,
      tables.outbox.sentOpId,
      tables.outbox.sentSeq,
      tables.outbox.sentPayload,
    ]) {
      await migrator.addColumn(tables.outbox, column);
    }
    for (final table in [
      tables.groups,
      tables.missingGroups,
      tables.groupMembers,
      tables.expenses,
      tables.expensePayers,
      tables.expenseSplits,
      tables.expenseItems,
      tables.expenseItemMembers,
      tables.settlements,
      tables.friends,
      tables.friendRequests,
      tables.lostChanges,
    ]) {
      await migrator.createTable(table);
    }
    for (final index in [
      tables.groupMembersByGroup,
      tables.expensesByDay,
      tables.settlementsByDay,
    ]) {
      await migrator.createIndex(index);
    }
  }
}
