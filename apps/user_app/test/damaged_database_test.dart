import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/db/database_store.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/auth/domain/account_state.dart';

import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/open_app.dart';

const _ana = 'ana-id';

/// A file can be damaged, for example when the phone lost its power. The app then says so and never shows
/// something else, such as "The server is busy".
void main() {
  late FakeSyncServer server;
  late FakeAuthRepository auth;
  late File file;

  setUp(() {
    server = FakeSyncServer()..setUpProfile(_ana, name: 'Ana Berg');
    auth = FakeAuthRepository(const SignedIn(_ana, canSync: true));
    final folder = Directory.systemTemp.createTempSync('fairnex_db_test');
    addTearDown(() => folder.deleteSync(recursive: true));
    file = File('${folder.path}/ana.sqlite');
  });

  Future<void> open(WidgetTester tester) => openApp(
    tester,
    auth: auth,
    server: server,
    databases: _OneFile(file),
    url: '/account',
  );

  void expectProblem() {
    expect(find.text('FairNex cannot start'), findsOneWidget);
    expect(
      find.textContaining('Changes that were not sent yet are lost.'),
      findsOneWidget,
    );
    expect(find.byType(AccountScreen), findsNothing);
  }

  /// Like a phone that has a change which is not sent, and whose file is then damaged in [tables].
  Future<void> damage(List<String> tables) async {
    final database = _OneFile(file).open(_ana);
    await database.open();
    await ProfileRepository(
      database,
      _ana,
    ).save(displayName: 'Ana Silva', defaultCurrency: 'EUR');
    final pages = await database
        .customSelect('SELECT tbl_name, rootpage FROM sqlite_master')
        .get();
    final size = (await database.customSelect('PRAGMA page_size').getSingle())
        .read<int>('page_size');
    await database.close();
    final raw = file.openSync(mode: FileMode.append);
    for (final page in pages) {
      if (!tables.contains(page.read<String>('tbl_name'))) continue;
      raw
        ..setPositionSync((page.read<int>('rootpage') - 1) * size)
        ..writeFromSync(List.filled(size, 0xAB));
    }
    raw.closeSync();
  }

  for (final tables in const [
    ['outbox'],
    ['profiles'],
    ['sync_state', 'outbox', 'profiles'],
  ]) {
    testWidgets('damaged from the start: ${tables.join(', ')}', (tester) async {
      await tester.runAsync(() => damage(tables));
      await open(tester);

      expectProblem();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(auth.calls, ['signOut']);
      expect(currentUrl(tester), '/welcome');
    });
  }

  for (final table in ['outbox', 'profiles']) {
    testWidgets('damaged while somebody uses the app: $table', (tester) async {
      await open(tester);
      expect(find.byType(AccountScreen), findsOneWidget);

      final database = ProviderScope.containerOf(
        tester.element(find.byType(AccountScreen)),
      ).read(currentDatabaseProvider)!;
      await database.customStatement('ALTER TABLE $table RENAME TO gone');
      database.markTablesUpdated(database.allTables);
      await tester.pumpAndSettle();

      expectProblem();
    });
  }
}

/// A device on which everybody has the same file.
class _OneFile implements DatabaseStore {
  _OneFile(this._file);

  final File _file;

  @override
  AppDatabase open(String userId) => AppDatabase(
    DatabaseConnection(NativeDatabase(_file), closeStreamsSynchronously: true),
  );

  @override
  Future<void> delete(String userId) async {}
}
