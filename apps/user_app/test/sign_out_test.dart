import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';
import 'package:user_app/features/auth/domain/sign_out.dart';

import 'support/console.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/memory_databases.dart';
import 'support/sync_device.dart';

const ana = SignedIn('ana-id', canSync: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAuthRepository auth;
  late FakeSyncServer server;
  late WatchedApi api;
  late MemoryDatabases databases;

  setUp(() {
    auth = FakeAuthRepository(ana);
    server = FakeSyncServer()..setUpProfile('ana-id');
    api = WatchedApi(server.connect('ana-id'));
    databases = MemoryDatabases();
  });

  /// The app of Ana, and everything that a dialog would show from now on.
  ({ProviderContainer app, SignOut signOut, List<SignOutState> seen}) start(
    FakeAsync time,
  ) {
    final app = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        databaseStoreProvider.overrideWithValue(databases),
        syncApiProvider.overrideWith((ref, userId) => api),
      ],
    );
    addTearDown(app.dispose);
    final seen = <SignOutState>[];
    app
      ..listen(syncRunnerProvider, (_, _) {})
      ..listen(profileSetupProvider, (_, _) {})
      ..listen(signOutProvider, (_, state) => seen.add(state));
    time.elapse(Duration.zero);
    return (app: app, signOut: app.read(signOutProvider.notifier), seen: seen);
  }

  void beOffline() =>
      api.onOverview = (send) =>
          throw const SyncFailure(SyncProblem.offline, 'no_answer');

  void answerAfter(Duration time) => api.onOverview = (send) async {
    await Future<void>.delayed(time);
    return send();
  };

  ProfileRepository profilesOf(ProviderContainer app) =>
      app.read(profileRepositoryProvider)!;

  Matcher left({int waiting = 0, int rejected = 0}) =>
      equals(SignOutChangesLeft(waiting: waiting, rejected: rejected));

  testInFakeTime('nothing waits: only the question is left', (time) {
    final (:app, :signOut, :seen) = start(time);

    time.finish(signOut.prepare());
    expect(seen, [isA<SignOutSending>(), isA<SignOutNothingLeft>()]);

    time.finish(signOut.signOut());
    expect(seen.skip(2), [isA<SignOutRunning>(), isA<SignOutIdle>()]);
    expect(auth.calls, ['signOut']);
    expect(app.read(currentAccountProvider), const SignedOut());
  });

  testInFakeTime('"Stay signed in" changes nothing', (time) {
    final (:app, :signOut, seen: _) = start(time);
    time.finish(signOut.prepare());

    signOut.cancel();
    time.elapse(const Duration(minutes: 1));

    expect(app.read(signOutProvider), isA<SignOutIdle>());
    expect(auth.calls, isEmpty);
  });

  testInFakeTime('what waits is sent first', (time) {
    beOffline();
    final (:app, :signOut, :seen) = start(time);
    time.finish(profilesOf(app).save(displayName: 'Ana'));
    api.onOverview = null;

    time.finish(signOut.prepare());

    expect(seen, [isA<SignOutSending>(), isA<SignOutNothingLeft>()]);
    expect(savedProfile(server, 'ana-id'), ('Ana', 'EUR', null));
  });

  testInFakeTime('offline it says how many changes would be lost', (time) {
    beOffline();
    final (:app, :signOut, :seen) = start(time);
    time
      ..finish(profilesOf(app).save(displayName: 'Ana'))
      ..finish(signOut.prepare());

    expect(seen, [isA<SignOutSending>(), left(waiting: 1)]);

    // "Sign out anyway".
    time.finish(signOut.signOut());
    expect(app.read(currentAccountProvider), const SignedOut());
    expect(app.read(signOutProvider), isA<SignOutIdle>());
  });

  testInFakeTime('a rejected change counts on its own', (time) {
    api.onSave = (request, send) =>
        throw SyncFailure.ofServer('PT422', 'invalid_payload');
    late SignOutState state;
    final console = consoleOf(() async {
      final (:app, :signOut, seen: _) = start(time);
      time
        ..finish(profilesOf(app).save(displayName: 'Ana'))
        ..finish(signOut.prepare());
      state = app.read(signOutProvider);
    });
    time.finish(console);

    expect(state, left(rejected: 1));
  });

  testInFakeTime('a server that never answers holds nobody for long', (time) {
    api.onOverview = (send) => Completer<Never>().future;
    final (:app, :signOut, :seen) = start(time);
    time.finish(profilesOf(app).save(displayName: 'Ana'));

    unawaited(signOut.prepare());
    time.elapse(const Duration(seconds: 9));
    expect(seen, [isA<SignOutSending>()]);
    time.elapse(const Duration(seconds: 2));

    expect(seen.last, left(waiting: 1));
  });

  testInFakeTime('a late answer turns the warning into the normal question', (
    time,
  ) {
    answerAfter(const Duration(seconds: 15));
    final (:app, :signOut, :seen) = start(time);
    time.finish(profilesOf(app).save(displayName: 'Ana'));

    unawaited(signOut.prepare());
    time.elapse(const Duration(seconds: 11));
    expect(seen.last, left(waiting: 1));
    time.elapse(const Duration(minutes: 1));

    expect(seen.last, isA<SignOutNothingLeft>());
  });

  testInFakeTime('a change that is made while it sends goes along', (time) {
    answerAfter(const Duration(seconds: 1));
    final (:app, :signOut, :seen) = start(time);
    time.finish(profilesOf(app).save(displayName: 'Ana'));

    unawaited(signOut.prepare());
    time
      ..elapse(const Duration(milliseconds: 1500))
      ..finish(profilesOf(app).save(displayName: 'Ana Silva'))
      ..elapse(const Duration(seconds: 8));

    // No warning in between.
    expect(seen, [isA<SignOutSending>(), isA<SignOutNothingLeft>()]);
    expect(savedProfile(server, 'ana-id'), ('Ana Silva', 'EUR', null));
  });

  testInFakeTime('a change that is made during the question counts', (time) {
    final (:app, :signOut, :seen) = start(time);
    time.finish(signOut.prepare());
    beOffline();

    // For example in another tab.
    time
      ..finish(profilesOf(app).save(displayName: 'Ana'))
      ..elapse(const Duration(seconds: 1));
    expect(seen.last, left(waiting: 1));

    api.onOverview = null;
    time.elapse(const Duration(minutes: 2));
    expect(seen.last, isA<SignOutNothingLeft>());
  });

  testInFakeTime('two quick calls do nothing twice', (time) {
    answerAfter(const Duration(seconds: 1));
    final (:app, :signOut, :seen) = start(time);
    time.elapse(const Duration(seconds: 5));
    var questions = 0;
    api.onOverview = (send) async {
      questions++;
      await Future<void>.delayed(const Duration(seconds: 1));
      return send();
    };
    time.finish(profilesOf(app).save(displayName: 'Ana'));

    unawaited(signOut.prepare());
    unawaited(signOut.prepare());
    // Too early: the person does not know yet what is lost.
    unawaited(signOut.signOut());
    signOut.cancel();
    time.elapse(const Duration(seconds: 10));
    expect(seen, [isA<SignOutSending>(), isA<SignOutNothingLeft>()]);
    // One run that sends, with a look before and after it, and the one that the change has asked for.
    expect(questions, lessThanOrEqualTo(4));

    final answer = Completer<void>();
    auth.answer = answer.future;
    unawaited(signOut.signOut());
    unawaited(signOut.signOut(everywhere: true));
    unawaited(signOut.prepare());
    signOut.cancel();
    time.elapse(const Duration(seconds: 1));
    expect(seen.last, isA<SignOutRunning>());
    answer.complete();
    time.elapse(const Duration(seconds: 1));
    expect(auth.calls, ['signOut']);
    expect(seen.last, isA<SignOutIdle>());
  });

  testInFakeTime('it waits for the database', (time) {
    final opening = Completer<void>();
    databases.opening = opening.future;
    final (app: _, :signOut, :seen) = start(time);

    unawaited(signOut.prepare());
    time.elapse(const Duration(seconds: 1));
    expect(seen, [isA<SignOutSending>()]);

    opening.complete();
    time.elapse(const Duration(seconds: 1));
    expect(seen.last, isA<SignOutNothingLeft>());
  });

  group('on all devices', () {
    const offline = SignInFailure(SignInProblem.offline);

    testInFakeTime('the server confirms it', (time) {
      final (:app, :signOut, seen: _) = start(time);
      time
        ..finish(signOut.prepare())
        ..finish(signOut.signOut(everywhere: true));

      expect(auth.calls, ['signOut everywhere']);
      expect(app.read(signOutProvider), isA<SignOutIdle>());
    });

    testInFakeTime('the server does not confirm it, until the next sign-in', (
      time,
    ) {
      final (:app, :signOut, :seen) = start(time);
      auth.failure = offline;
      time
        ..finish(signOut.prepare())
        ..finish(signOut.signOut(everywhere: true));

      expect(seen.last, isA<SignOutOthersStay>());
      expect(app.read(currentAccountProvider), const SignedOut());

      auth
        ..failure = null
        ..current = ana;
      time.elapse(Duration.zero);
      expect(seen.last, isA<SignOutIdle>());
    });

    testInFakeTime('an answer that comes after the next sign-in is no news', (
      time,
    ) {
      final (app: _, :signOut, :seen) = start(time);
      time.finish(signOut.prepare());
      final answer = Completer<void>();
      auth
        ..failure = offline
        ..answer = answer.future;
      unawaited(signOut.signOut(everywhere: true));
      time.elapse(const Duration(seconds: 1));
      auth.current = ana;
      time.elapse(const Duration(seconds: 1));

      answer.complete();
      time.elapse(const Duration(seconds: 1));

      expect(seen.last, isA<SignOutIdle>());
      expect(seen, isNot(contains(isA<SignOutOthersStay>())));
    });
  });

  testInFakeTime('a device that cannot note it says so, and tries again', (
    time,
  ) {
    final (:app, :signOut, :seen) = start(time);
    time.finish(signOut.prepare());
    auth.failure = const SignInFailure(SignInProblem.unknown);

    time.finish(signOut.signOut());
    expect(seen.last, isA<SignOutFailed>());
    expect(app.read(currentAccountProvider), ana);

    // The answer is used up. "Try again" asks once more.
    auth.failure = null;
    time.finish(signOut.signOut());
    expect(app.read(currentAccountProvider), ana);
    time
      ..finish(signOut.prepare())
      ..finish(signOut.signOut());
    expect(app.read(currentAccountProvider), const SignedOut());
    expect(seen.last, isA<SignOutIdle>());
  });

  testInFakeTime('changes that cannot be counted keep nobody from leaving', (
    time,
  ) {
    late ProviderContainer container;
    late List<SignOutState> states;
    final console = consoleOf(() async {
      final (:app, :signOut, :seen) = start(time);
      container = app;
      states = seen;
      time
        ..finish(app.read(currentDatabaseProvider)!.close())
        ..finish(signOut.prepare());
    });

    expect(time.finish(console), contains('could not be counted'));
    expect(states, [isA<SignOutSending>(), isA<SignOutUncounted>()]);

    time.finish(container.read(signOutProvider.notifier).signOut());
    expect(auth.calls, ['signOut']);
    expect(container.read(currentAccountProvider), const SignedOut());
  });

  group('in another tab, somebody else signs in', () {
    const ben = SignedIn('ben-id', canSync: true);

    setUp(() => server.setUpProfile('ben-id'));

    testInFakeTime('the question for Ana does not sign out Ben', (time) {
      final (:app, :signOut, :seen) = start(time);
      time.finish(signOut.prepare());
      expect(seen.last, isA<SignOutNothingLeft>());

      auth.current = ben;
      time.elapse(Duration.zero);
      expect(seen.last, isA<SignOutIdle>());
      time.finish(signOut.signOut());

      expect(auth.calls, isEmpty);
      expect(app.read(currentAccountProvider), ben);
    });

    testInFakeTime('what was still being sent asks Ben nothing', (time) {
      answerAfter(const Duration(seconds: 3));
      final (:app, :signOut, :seen) = start(time);
      time.finish(profilesOf(app).save(displayName: 'Ana'));
      unawaited(signOut.prepare());
      time.elapse(const Duration(seconds: 1));

      auth.current = ben;
      time.elapse(const Duration(minutes: 1));

      expect(seen, [isA<SignOutSending>(), isA<SignOutIdle>()]);
    });

    testInFakeTime('Ben can sign out while the sign-out of Ana waits for the '
        'server', (time) {
      final (:app, :signOut, :seen) = start(time);
      time.finish(signOut.prepare());
      final answer = Completer<void>();
      auth.answer = answer.future;
      unawaited(signOut.signOut(everywhere: true));
      time.elapse(const Duration(seconds: 1));
      expect(seen.last, isA<SignOutRunning>());

      auth.current = ben;
      time.elapse(Duration.zero);
      expect(seen.last, isA<SignOutIdle>());
      time.finish(signOut.prepare());
      expect(seen.last, isA<SignOutNothingLeft>());

      // The late answer for Ana does not close the question for Ben.
      answer.complete();
      time.elapse(const Duration(seconds: 1));
      expect(seen.last, isA<SignOutNothingLeft>());
      time.finish(signOut.signOut());
      expect(auth.calls, ['signOut everywhere', 'signOut']);
      expect(app.read(currentAccountProvider), const SignedOut());
    });
  });

  testInFakeTime('a page without a question signs out at once, but once', (
    time,
  ) {
    final (:app, :signOut, seen: _) = start(time);
    final answer = Completer<void>();
    auth.answer = answer.future;
    unawaited(signOut.signOutAtOnce());
    unawaited(signOut.signOutAtOnce());
    answer.complete();
    time.elapse(Duration.zero);

    expect(auth.calls, ['signOut']);
    expect(app.read(currentAccountProvider), const SignedOut());
  });

  for (final isSending in [true, false]) {
    testInFakeTime('the server ends the session meanwhile: no question is '
        'left, while sending: $isSending', (time) {
      late List<SignOutState> states;
      final console = consoleOf(() async {
        final (:app, :signOut, :seen) = start(time);
        states = seen;
        if (isSending) answerAfter(const Duration(seconds: 1));
        time.finish(profilesOf(app).save(displayName: 'Ana'));
        unawaited(signOut.prepare());
        time.elapse(Duration(milliseconds: isSending ? 500 : 5000));

        auth.current = const SignedOut(endedByServer: true);
        time.elapse(const Duration(minutes: 1));
      });

      expect(time.finish(console), isEmpty);
      expect(states.last, isA<SignOutIdle>());
      expect(auth.calls, isEmpty);
    });
  }

  test('two states are equal when a dialog shows the same', () {
    const state = SignOutChangesLeft(waiting: 1, rejected: 2);
    expect(state, SignOutChangesLeft(waiting: [1].first, rejected: 2));
    expect(
      state.hashCode,
      SignOutChangesLeft(waiting: [1].first, rejected: 2).hashCode,
    );
    expect(state, isNot(const SignOutChangesLeft(waiting: 2, rejected: 1)));
  });
}
