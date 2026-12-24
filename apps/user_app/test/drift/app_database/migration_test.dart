import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;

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
      // As far as the new version knows, it was never sent.
      expect(
        (change.sentOpId, change.sentSeq, change.sentPayload),
        (null, null, null),
      );
    });
  }

  group('from version 1', () {
    late File file;

    setUp(() async {
      final folder = Directory.systemTemp.createTempSync('fairnex_migration');
      addTearDown(() => folder.deleteSync(recursive: true));
      file = File('${folder.path}/ana.sqlite');

      final old = v1.DatabaseAtV1(NativeDatabase(file));
      for (final statement in const [
        "INSERT INTO sync_state (device_id, last_seq, epoch) VALUES ('phone', 7, 3)",
        'INSERT INTO profiles (id, display_name, default_currency, is_outdated) '
            "VALUES ('ana-id', 'Ana', 'EUR', 1)",
        'INSERT INTO outbox (kind, row_id, op_id, seq, payload, tries, last_error, state) '
            "VALUES ('profile', 'ana-id', 'operation', 7, '{\"display_name\":\"Ana\"}', 2, 'XX000', "
            "'waiting')",
      ]) {
        await old.customStatement(statement);
      }
      await old.close();
    });

    Future<void> checkData(AppDatabase database) async {
      await database.validateDatabaseSchema();
      final state = await database.select(database.syncState).getSingle();
      expect((state.deviceId, state.lastSeq, state.epoch), ('phone', 7, 3));
      final profile = await database.select(database.profiles).getSingle();
      expect(
        (profile.displayName, profile.defaultCurrency, profile.isOutdated),
        ('Ana', 'EUR', true),
      );
      expect(
        await database.select(database.outbox).getSingle(),
        const OutboxRow(
          kind: OutboxKind.profile,
          rowId: 'ana-id',
          opId: 'operation',
          seq: 7,
          payload: '{"display_name":"Ana"}',
          tries: 2,
          lastError: 'XX000',
          state: OutboxState.waiting,
        ),
      );
    }

    test('the profile and a waiting change stay', () async {
      final database = AppDatabase(NativeDatabase(file));
      addTearDown(database.close);

      await database.open();

      await checkData(database);
    });

    test('an app that is stopped at any point of the upgrade starts '
        'again', () async {
      final before = file.readAsBytesSync();
      var stops = 0;
      for (var isDone = false; !isDone; stops++) {
        file.writeAsBytesSync(before);
        final stopped = AppDatabase(
          NativeDatabase(file).interceptWith(_StopAfter(stops)),
        );
        try {
          await stopped.open();
          isDone = true;
        } on _Stopped {
          // As if the system had ended the app.
        }
        await stopped.close();

        final again = AppDatabase(NativeDatabase(file));
        await again.open();
        await checkData(again);
        await again.close();
      }
      // One more statement each time, up to the whole upgrade.
      expect(stops, greaterThan(15));
    });
  });
}

class _Stopped implements Exception {}

/// Lets only so many statements through that change the tables.
class _StopAfter extends QueryInterceptor {
  _StopAfter(this._left);

  int _left;

  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) =>
      super.ensureOpen(executor, _WatchedUser(user, this));

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (_left-- == 0) throw _Stopped();
    return super.runCustom(executor, statement, args);
  }
}

/// Drift upgrades with an executor of its own, which no interceptor sees otherwise.
class _WatchedUser implements QueryExecutorUser {
  _WatchedUser(this._user, this._interceptor);

  final QueryExecutorUser _user;
  final QueryInterceptor _interceptor;

  @override
  int get schemaVersion => _user.schemaVersion;

  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) =>
      _user.beforeOpen(executor.interceptWith(_interceptor), details);
}
