import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/l10n/app_language.dart';
import 'package:user_app/core/l10n/generated/app_localizations_de.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/domain/profile.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

import 'support/auth_device.dart';
import 'support/console.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/memory_databases.dart';
import 'support/sync_device.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, String> saved;

  setUp(() => saved = {});

  /// Starts the app with what the device has saved.
  Future<ProviderContainer> start({
    void Function()? onRead,
    Future<void> Function()? onWrite,
  }) async => ProviderContainer.test(
    overrides: [
      authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      languageStoreProvider.overrideWithValue(
        await LanguageStore.open(
          FakePreferences(saved, onRead: onRead, before: onWrite),
        ),
      ),
    ],
  );

  test('a new device has no choice: the app speaks its language', () async {
    final app = await start();

    expect(app.read(appLanguageProvider), isNull);
    expect(saved, isEmpty);
  });

  test('a choice counts at once and after a restart', () async {
    var app = await start();
    app.read(appLanguageProvider.notifier).choose(const Locale('de'));
    expect(app.read(appLanguageProvider), const Locale('de'));
    await pumpEventQueue();

    app = await start();
    expect(app.read(appLanguageProvider), const Locale('de'));
  });

  test('null goes back to the language of the device', () async {
    saved['language'] = 'de';
    var app = await start();

    app.read(appLanguageProvider.notifier).choose(null);
    expect(app.read(appLanguageProvider), isNull);
    await pumpEventQueue();

    app = await start();
    expect(app.read(appLanguageProvider), isNull);
    expect(saved, isEmpty);
  });

  test('a saved language that the app does not have is no choice', () async {
    saved['language'] = 'xx';

    expect((await start()).read(appLanguageProvider), isNull);
  });

  test('the app also starts when the choice cannot be read', () async {
    late ProviderContainer app;
    final console = await consoleOf(() async {
      app = await start(onRead: () => throw StateError('broken'));
    });

    expect(app.read(appLanguageProvider), isNull);
    expect(console, contains('could not be read or saved [StateError]'));
  });

  test('a choice that cannot be saved still counts until the end', () async {
    final app = await start(onWrite: () => throw StateError('full'));
    final console = await consoleOf(
      () => app.read(appLanguageProvider.notifier).choose(const Locale('de')),
    );

    expect(app.read(appLanguageProvider), const Locale('de'));
    expect(console, contains('could not be read or saved [StateError]'));
  });

  test('every choice has a name, and languages have their own', () {
    final l10n = AppLocalizationsDe();

    expect(
      [for (final choice in languageChoices) languageLabel(l10n, choice)],
      ['Wie auf diesem Gerät', 'English', 'Deutsch'],
    );
  });

  group('with somebody signed in', () {
    const ana = 'ana-id';
    late FakeSyncServer server;
    late WatchedApi api;
    late MemoryDatabases databases;

    /// The app of Ana, with a server that can be out of reach.
    Future<ProviderContainer> startWithAna() async {
      final app = ProviderContainer.test(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(const SignedIn(ana, canSync: true)),
          ),
          databaseStoreProvider.overrideWithValue(databases),
          syncApiProvider.overrideWith((ref, userId) => api),
          languageStoreProvider.overrideWithValue(
            await LanguageStore.open(FakePreferences(saved)),
          ),
        ],
      );
      app
        ..listen(syncRunnerProvider, (_, _) {})
        ..listen(profileSetupProvider, (_, _) {});
      await pumpEventQueue();
      return app;
    }

    setUp(() {
      server = FakeSyncServer()..setUpProfile(ana);
      api = WatchedApi(server.connect(ana));
      databases = MemoryDatabases();
    });

    Object? locale() => server.profileOf(ana)['locale'];

    test('the server hears of the choice, also of the way back', () async {
      final app = await startWithAna();

      app.read(appLanguageProvider.notifier).choose(const Locale('de'));
      await pumpEventQueue();
      expect(locale(), 'de');
      expect(saved['language'], 'de');

      app.read(appLanguageProvider.notifier).choose(null);
      await pumpEventQueue();
      expect(locale(), isNull);
      expect(saved, isEmpty);
    });

    test('a choice of another device does not change this one', () async {
      server.profileOf(ana)['locale'] = 'de';
      final app = await startWithAna();

      expect(app.read(currentProfileProvider)!.locale, 'de');
      expect(app.read(appLanguageProvider), isNull);
    });

    test('a choice before the profile is loaded counts too, and nobody is '
        'asked for a name that the server has', () async {
      api.onOverview = (send) =>
          throw const SyncFailure(SyncProblem.offline, 'no_answer');
      final app = await startWithAna();
      final seen = <ProfileSetup>[];
      app.listen(
        profileSetupProvider,
        (_, setup) => seen.add(setup),
        fireImmediately: true,
      );

      app.read(appLanguageProvider.notifier).choose(const Locale('de'));
      await pumpEventQueue();
      expect(app.read(appLanguageProvider), const Locale('de'));
      expect(locale(), isNull);

      api.onOverview = null;
      await app.read(syncRunnerProvider)!.syncNow();
      await pumpEventQueue();
      expect(savedProfile(server, ana), ('Mara', 'EUR', 'de'));
      expect(seen, [ProfileSetup.unknown, ProfileSetup.done]);
    });

    test('a database that does not open keeps nobody from choosing', () async {
      databases.opening = Future.error(StateError('Dinner with Ben'))..ignore();
      late ProviderContainer app;
      final console = await consoleOf(() async {
        app = await startWithAna();
        app.read(appLanguageProvider.notifier).choose(const Locale('de'));
        await pumpEventQueue();
      });

      expect(app.read(appLanguageProvider), const Locale('de'));
      expect(saved['language'], 'de');
      expect(console, contains('could not be saved in the profile [State'));
      expect(console, isNot(contains('Ben')));
    });
  });
}
