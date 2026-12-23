import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';

import 'generated/schema.dart';

/// `generated/` and `drift_schemas/` hold the tables of every version. The steps for a new one are in
/// docs/ARCHITECTURE.md, "Local database".
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final verifier = SchemaVerifier(GeneratedHelper());

  test('the tables of the current version are saved', () {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);

    expect(GeneratedHelper.versions.last, database.schemaVersion);
  });

  for (final version in GeneratedHelper.versions) {
    test('version $version becomes the current one', () async {
      final old = await verifier.schemaAt(version);
      old.rawDatabase.execute(
        'INSERT INTO outbox (kind, row_id, op_id, seq, payload, state) '
        "VALUES ('profile', 'ana-id', 'operation', 7, '{}', 'waiting')",
      );
      final database = AppDatabase(old.newConnection());
      addTearDown(database.close);

      await database.open();

      // It compares with the tables in the code, so it also fails when somebody changes them without a
      // new version.
      await database.validateDatabaseSchema();
      // An update of the app must not lose what the server does not have yet.
      final change = await database.select(database.outbox).getSingle();
      expect((change.opId, change.seq), ('operation', 7));
    });
  }
}
