import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

import 'support/console.dart';
import 'support/fake_auth_repository.dart';
import 'support/memory_databases.dart';

const ana = SignedIn('ana', canSync: true);
const ben = SignedIn('ben', canSync: true);

void main() {
  late FakeAuthRepository auth;
  late MemoryDatabases databases;

  /// The app while [account] uses the device.
  ProviderContainer start(AccountState account) {
    auth = FakeAuthRepository(account);
    final container = ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        databaseStoreProvider.overrideWithValue(databases),
      ],
    );
    container.listen(currentDatabaseReadyProvider, (_, _) {});
    return container;
  }

  setUp(() => databases = MemoryDatabases());

  test('nobody has no database', () async {
    final container = start(const SignedOut());

    await container.read(currentDatabaseReadyProvider.future);

    expect(container.read(currentDatabaseProvider), isNull);
    expect(databases.calls, isEmpty);
  });

  test('opens after a sign-in and closes after a sign-out', () async {
    final container = start(const SignedOut());

    auth.current = ana;
    await pumpEventQueue();
    await container.read(currentDatabaseReadyProvider.future);
    final database = container.read(currentDatabaseProvider)!;
    expect(databases.calls, ['open ana']);
    await database.select(database.profiles).get();

    // Nobody asks for the database here: that must happen by itself.
    auth.current = const SignedOut();
    await pumpEventQueue();

    expect(databases.calls, ['open ana', 'close ana']);
    expect(container.read(currentDatabaseProvider), isNull);
    await expectLater(
      database.select(database.profiles).get(),
      throwsStateError,
    );
  });

  test(
    'another person gets another database, and the old one closes',
    () async {
      final container = start(ana);
      await container.read(currentDatabaseReadyProvider.future);
      final seen = <AppDatabase?>[];
      container.listen(currentDatabaseProvider, (_, database) {
        seen.add(database);
      }, fireImmediately: true);

      auth.current = ben;
      await pumpEventQueue();
      await container.read(currentDatabaseReadyProvider.future);

      expect(databases.calls, ['open ana', 'close ana', 'open ben']);
      expect(seen.toSet(), hasLength(2));
      expect(container.read(currentDatabaseProvider), seen.last);
      await expectLater(seen.first!.open(), throwsStateError);
      await seen.last!.open();
    },
  );

  test('stays open when only the sync changes', () async {
    final container = start(ana);
    final database = container.read(currentDatabaseProvider);

    auth.current = const SignedIn('ana', canSync: false);
    await pumpEventQueue();
    auth.current = ana;
    await pumpEventQueue();

    expect(container.read(currentDatabaseProvider), same(database));
    expect(databases.calls, ['open ana']);
  });

  test('gives up after 15 seconds', () {
    fakeAsync((async) {
      databases.opening = Completer<void>().future;
      final container = start(ana);
      AsyncValue<void> ready() => container.read(currentDatabaseReadyProvider);

      async.elapse(const Duration(seconds: 14));
      expect(ready().hasError, isFalse);

      async.elapse(const Duration(seconds: 1));
      expect(ready().error, isA<TimeoutException>());

      // Not even later: Riverpod would try again by itself.
      async.elapse(const Duration(minutes: 5));
      expect(databases.calls, ['open ana']);
    });
  });

  test('a failure reaches the console without its message', () async {
    late ProviderContainer container;
    final console = await consoleOf(() async {
      databases.opening = Future.error(StateError('Dinner with Ben'))..ignore();
      container = start(ana);
      await pumpEventQueue();
    });

    expect(container.read(currentDatabaseReadyProvider).error, isStateError);
    expect(
      console,
      startsWith('The local database cannot be opened [StateError]'),
    );
    expect(console, isNot(contains('Ben')));
  });

  test('after a failure, the next person can work', () async {
    databases.opening = Future.error(StateError('broken'))..ignore();
    final container = start(ana);
    await consoleOf(pumpEventQueue);
    expect(container.read(currentDatabaseReadyProvider).hasError, isTrue);

    databases.opening = null;
    await consoleOf(() async {
      auth.current = const SignedOut();
      await pumpEventQueue();
    });
    expect(container.read(currentDatabaseReadyProvider).hasError, isFalse);
    auth.current = ben;
    await pumpEventQueue();

    await container.read(currentDatabaseReadyProvider.future);
    expect(container.read(currentDatabaseReadyProvider).hasError, isFalse);
  });

  test('what cannot be read later counts too, but only for the person whose it '
      'is', () async {
    final container = start(ana);
    await container.read(currentDatabaseReadyProvider.future);
    final ready = container.read(currentDatabaseReadyProvider.notifier);
    final ofAna = container.read(currentDatabaseProvider);
    auth.current = ben;
    await pumpEventQueue();

    final console = await consoleOf(() async {
      await ready.fail(ofAna, StateError('Dinner'), StackTrace.empty);
      expect(container.read(currentDatabaseReadyProvider).hasError, isFalse);

      final ofBen = container.read(currentDatabaseProvider);
      for (var i = 0; i < 2; i++) {
        await ready.fail(ofBen, StateError('Dinner'), StackTrace.empty);
        expect(
          container.read(currentDatabaseReadyProvider).error,
          isStateError,
        );
      }
    });
    expect(
      'The local database cannot be read [StateError]'.allMatches(console),
      hasLength(1),
    );
    expect(console, isNot(contains('Dinner')));

    // The next person starts anew.
    auth.current = ana;
    await pumpEventQueue();
    await container.read(currentDatabaseReadyProvider.future);
    expect(container.read(currentDatabaseReadyProvider).hasError, isFalse);
  });

  test('a sign-out while it opens is no problem of the device', () async {
    final opening = Completer<void>();
    databases.opening = opening.future;
    final container = start(ana);
    final console = await consoleOf(() async {
      await pumpEventQueue();
      auth.current = const SignedOut();
      await pumpEventQueue();
      opening.complete();
    });

    expect(console, isEmpty);
    expect(container.read(currentDatabaseReadyProvider).hasError, isFalse);
  });

  test('without a store the mistake is clear', () {
    final container = ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(ana)),
      ],
    );

    expect(
      () => container.read(currentDatabaseProvider),
      throwsA(
        predicate(
          (error) => '$error'.contains('Override databaseStoreProvider'),
        ),
      ),
    );
  });
}
