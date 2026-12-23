import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/domain/profile.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

import 'support/console.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/memory_databases.dart';
import 'support/open_app.dart';
import 'support/sync_device.dart';

const ana = SignedIn('ana-id', canSync: true);
const ben = SignedIn('ben-id', canSync: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAuthRepository auth;
  late FakeSyncServer server;
  late Map<String, WatchedApi> apis;

  /// The app while [account] uses the device.
  Future<ProviderContainer> start(AccountState account) async {
    auth = FakeAuthRepository(account);
    final container = ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        databaseStoreProvider.overrideWithValue(MemoryDatabases()),
        syncApiProvider.overrideWith(
          (ref, userId) => apis[userId] ??= WatchedApi(server.connect(userId)),
        ),
      ],
    );
    container
      ..listen(syncRunnerProvider, (_, _) {})
      ..listen(currentSyncStatusProvider, (_, _) {})
      ..listen(profileSetupProvider, (_, _) {});
    await pumpEventQueue();
    return container;
  }

  Future<void> change(AccountState account) async {
    auth.current = account;
    await pumpEventQueue();
  }

  setUp(() {
    server = FakeSyncServer();
    apis = {};
    server.profileOf('ana-id').addAll({
      'display_name': 'Ana',
      'default_currency': 'EUR',
    });
  });

  test('nobody has no sync and no profile', () async {
    final container = await start(const SignedOut());

    expect(container.read(syncRunnerProvider), isNull);
    expect(container.read(profileRepositoryProvider), isNull);
    expect(container.read(currentProfileProvider), isNull);
    expect(container.read(profileSetupProvider), ProfileSetup.unknown);
  });

  test('after a sign-in the profile loads by itself', () async {
    final container = await start(const SignedOut());

    await change(ana);

    expect(container.read(currentSyncStatusProvider).phase, SyncPhase.upToDate);
    expect(container.read(currentProfileProvider)!.displayName, 'Ana');
    expect(container.read(profileSetupProvider), ProfileSetup.done);
  });

  test('a new person has to fill in the profile', () async {
    final container = await start(ben);
    expect(container.read(profileSetupProvider), ProfileSetup.missing);

    final profiles = container.read(profileRepositoryProvider)!;
    await profiles.save(displayName: 'Ben');
    await pumpEventQueue();
    expect(container.read(profileSetupProvider), ProfileSetup.missing);

    await profiles.save(defaultCurrency: 'EUR');
    await pumpEventQueue();
    expect(container.read(profileSetupProvider), ProfileSetup.done);
    expect(savedProfile(server, 'ben-id'), ('Ben', 'EUR', null));
  });

  test('without a connection the app does not know whether the profile is '
      'there', () async {
    apis['ana-id'] = WatchedApi(server.connect('ana-id'))
      ..onOverview = (send) =>
          throw const SyncFailure(SyncProblem.offline, 'no_answer');
    final container = await start(ana);

    expect(container.read(profileSetupProvider), ProfileSetup.unknown);
    expect(container.read(currentSyncStatusProvider).phase, SyncPhase.offline);

    apis['ana-id']!.onOverview = null;
    await container.read(syncRunnerProvider)!.syncNow();
    await pumpEventQueue();
    expect(container.read(profileSetupProvider), ProfileSetup.done);
  });

  test('the next person never sees the profile of the last one', () async {
    final container = await start(ana);
    final seen = <Profile?>[];
    container.listen(currentProfileProvider, (_, profile) => seen.add(profile));
    final first = container.read(syncRunnerProvider);

    await change(ben);

    expect(seen.map((profile) => profile?.id), [null, 'ben-id']);
    expect(container.read(profileSetupProvider), ProfileSetup.missing);
    expect(container.read(syncRunnerProvider), isNot(same(first)));
  });

  test('a lost sign-in stops the sync, the next one starts it', () async {
    final container = await start(ana);
    final runner = container.read(syncRunnerProvider);
    SyncPhase phase() => container.read(currentSyncStatusProvider).phase;

    final connection = server.connect('ana-id')..signedIn = null;
    apis['ana-id']!.onOverview = (_) => connection.overview();
    await change(const SignedIn('ana-id', canSync: false));
    expect(phase(), SyncPhase.signInAgain);
    expect(container.read(currentProfileProvider)!.displayName, 'Ana');

    connection.signedIn = 'ana-id';
    await change(ana);
    expect(phase(), SyncPhase.upToDate);
    expect(container.read(syncRunnerProvider), same(runner));
  });

  test('a sign-out ends the sync without a word', () async {
    late ProviderContainer container;
    final console = await consoleOf(() async {
      container = await start(ana);
      final runner = container.read(syncRunnerProvider)!;
      // In the middle of a run.
      apis['ana-id']!.onOverview = (send) async {
        final answer = await send();
        await change(const SignedOut());
        return answer;
      };
      await runner.syncNow();
      await pumpEventQueue();
    });

    expect(container.read(syncRunnerProvider), isNull);
    expect(console, isEmpty);
  });

  test('syncs when the app comes back to the front', () async {
    final container = await start(ana);
    server.profileOf('ana-id')['display_name'] = 'Ana Silva';

    final binding = TestWidgetsFlutterBinding.instance;
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await pumpEventQueue();

    expect(container.read(currentProfileProvider)!.displayName, 'Ana Silva');
  });

  test('nothing but the database says that it does not open', () async {
    final uncaught = <Object>[];
    late ProviderContainer container;
    final console = await consoleOf(
      () => runZonedGuarded(() async {
        container = ProviderContainer.test(
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuthRepository(ana)),
            databaseStoreProvider.overrideWithValue(
              MemoryDatabases()
                ..opening = (Future.error(StateError('broken'))..ignore()),
            ),
          ],
        );
        container
          ..listen(currentDatabaseReadyProvider, (_, _) {})
          ..listen(profileSetupProvider, (_, _) {});
        await pumpEventQueue();
      }, (error, _) => uncaught.add(error)),
    );

    expect(uncaught, isEmpty);
    expect(container.read(profileSetupProvider), ProfileSetup.unknown);
    expect(console, startsWith('The local database cannot be opened'));
  });

  test('does nothing while the database does not open', () async {
    auth = FakeAuthRepository(ana);
    final container = ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        databaseStoreProvider.overrideWithValue(
          MemoryDatabases()
            ..opening = (Future.error(StateError('broken'))..ignore()),
        ),
        server.override,
      ],
    );
    final console = await consoleOf(() async {
      container.listen(syncRunnerProvider, (_, _) {});
      await pumpEventQueue();
    });

    expect(container.read(syncRunnerProvider), isNull);
    expect(console, isNot(contains('sync')));
  });

  testWidgets('the app keeps the sync going, whatever page is open', (
    tester,
  ) async {
    final auth = FakeAuthRepository(ben);
    await openApp(tester, auth: auth, server: server);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
    );

    await container.read(profileRepositoryProvider)!.save(displayName: 'Ben');
    await tester.pumpAndSettle();

    expect(savedProfile(server, 'ben-id'), ('Ben', null, null));
  });
}
