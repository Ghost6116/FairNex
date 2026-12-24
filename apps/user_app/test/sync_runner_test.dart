import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_runner.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/groups/domain/group_type.dart';

import 'support/fake_sync_server.dart';
import 'support/sync_device.dart';

const ana = 'ana-id';
const offline = SyncFailure(SyncProblem.offline, 'no_answer');

void main() {
  late FakeSyncServer server;
  late SyncDevice phone;

  /// When the app asked the server for news, in seconds since the start.
  late List<double> questions;

  /// When set, every question gets this error.
  SyncFailure? failure;

  /// How long every question takes.
  late Duration duration;

  final console = <String>[];

  const nothing = (waiting: 0, rejected: 0);

  setUp(() {
    server = FakeSyncServer();
    phone = SyncDevice(server, ana);
    questions = [];
    failure = null;
    duration = Duration.zero;
    console.clear();
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) => console.add(text!);
    addTearDown(() => debugPrint = debugPrintBefore);
  });

  SyncRunner start(FakeAsync time) {
    phone.api.onOverview = (send) async {
      questions.add(time.elapsed.inMilliseconds / 1000);
      await Future<void>.delayed(duration);
      if (failure case final failure?) throw failure;
      return send();
    };
    final runner = SyncRunner(
      database: phone.database,
      api: phone.api,
      ownerId: ana,
      random: Random(1),
    );
    addTearDown(runner.dispose);
    return runner;
  }

  testInFakeTime('runs at the start and then waits for a reason', (time) {
    final runner = start(time);
    expect(runner.status, const SyncStatus());
    time.elapse(const Duration(hours: 1));

    expect(questions, hasLength(1));
    expect(runner.status.phase, SyncPhase.upToDate);
    expect(runner.status.lastSync, isNotNull);
    expect(time.pendingTimers, isEmpty);
  });

  testInFakeTime('sends a change by itself', (time) {
    final runner = start(time);
    time.elapse(const Duration(minutes: 1));
    final seen = <(SyncPhase, int)>[];
    runner.statuses.listen(
      (status) => seen.add((status.phase, status.waiting)),
    );

    time
      ..finish(phone.profiles.save(displayName: 'Ana'))
      ..elapse(const Duration(seconds: 1));

    expect(savedProfile(server, ana), ('Ana', null, null));
    expect(seen.map((status) => status.$1).toSet(), {
      SyncPhase.syncing,
      SyncPhase.upToDate,
    });
    expect(seen, contains((SyncPhase.syncing, 1)));
    expect(seen.last, (SyncPhase.upToDate, 0));
  });

  testInFakeTime('sends what was here before the start only once', (time) {
    time.finish(phone.profiles.save(displayName: 'Ana'));
    start(time);
    time.elapse(const Duration(minutes: 1));

    expect(server.requests, hasLength(1));
    // Before the change and after it.
    expect(questions, [0, 0]);
  });

  testInFakeTime('never runs twice at the same time', (time) {
    duration = const Duration(seconds: 5);
    final runner = start(time);
    time.elapse(const Duration(seconds: 1));

    // Whoever asks during a run gets one more, all of them together.
    var done = 0;
    for (var i = 0; i < 3; i++) {
      unawaited(runner.syncNow().then((_) => done++));
    }
    time.elapse(const Duration(seconds: 8));
    expect(questions, [0, 5]);
    expect(done, 0);

    time.elapse(const Duration(seconds: 2));
    expect(done, 3);
    time.elapse(const Duration(minutes: 1));
    expect(questions, [0, 5]);
  });

  testInFakeTime('also not when somebody asks again at once', (time) {
    duration = const Duration(seconds: 5);
    final runner = start(time);
    time.elapse(const Duration(minutes: 1));
    questions.clear();

    // The first one asks again before the next run, for the second one, has begun.
    unawaited(runner.syncNow().then((_) => runner.syncNow()));
    unawaited(runner.syncNow());
    time.elapse(const Duration(minutes: 1));

    expect(questions, [60, 65]);
  });

  testInFakeTime('tries again after growing pauses', (time) {
    failure = offline;
    final runner = start(time);
    time.elapse(const Duration(minutes: 5));

    expect(runner.status.phase, SyncPhase.offline);
    expect(runner.status.lastSync, isNull);
    final pauses = [
      for (var i = 1; i < questions.length; i++)
        questions[i] - questions[i - 1],
    ];
    for (final (i, shortest) in const [2, 4, 8, 16, 32, 60, 60].indexed) {
      // Up to a quarter more, by chance.
      expect(pauses[i], inInclusiveRange(shortest, shortest * 1.25));
    }
    expect(pauses, isNot(everyElement(isIn([2, 4, 8, 16, 32, 60]))));

    // The first success ends that.
    failure = null;
    time.elapse(const Duration(seconds: 80));
    expect(runner.status.phase, SyncPhase.upToDate);
    failure = offline;
    questions.clear();
    unawaited(runner.syncNow());
    time.elapse(const Duration(seconds: 3));
    expect(questions, hasLength(2));
  });

  testInFakeTime('a change or a signal does not wait for the pause', (time) {
    failure = offline;
    final runner = start(time);
    time.elapse(const Duration(minutes: 5));
    questions.clear();

    time.finish(phone.profiles.save(displayName: 'Ana'));
    time.elapse(const Duration(milliseconds: 100));
    expect(questions, hasLength(1));
    expect(runner.status.phase, SyncPhase.offline);
    expect(runner.status.waiting, 1);

    failure = null;
    unawaited(runner.syncNow());
    time.elapse(const Duration(milliseconds: 100));
    expect(runner.status.phase, SyncPhase.upToDate);
    expect(savedProfile(server, ana), ('Ana', null, null));
  });

  testInFakeTime('the limit of the day is no missing connection', (time) {
    server.writesToday[ana] = 2000;
    final runner = start(time);
    time
      ..finish(phone.profiles.save(displayName: 'Ana'))
      ..elapse(const Duration(seconds: 1));

    expect(runner.status.phase, SyncPhase.delayed);
    expect(runner.status.waiting, 1);

    server.writesToday[ana] = 0;
    time.elapse(const Duration(minutes: 2));
    expect(runner.status.phase, SyncPhase.upToDate);
  });

  for (final (problem, phase) in [
    (SyncProblem.signInAgain, SyncPhase.signInAgain),
    (SyncProblem.accountDisabled, SyncPhase.accountDisabled),
  ]) {
    testInFakeTime('stops for ${problem.name}', (time) {
      failure = SyncFailure(problem, 'stop');
      final runner = start(time);
      time
        ..finish(phone.profiles.save(displayName: 'Ana'))
        ..elapse(const Duration(hours: 1));

      expect(runner.status.phase, phase);
      expect(runner.status.waiting, 1);
      final before = questions.length;
      time.elapse(const Duration(hours: 1));
      expect(questions, hasLength(before));

      // For example after the person has signed in again.
      failure = null;
      time.finish(runner.syncNow());
      expect(runner.status.phase, SyncPhase.upToDate);
      expect(savedProfile(server, ana), ('Ana', null, null));
    });
  }

  testInFakeTime('late requests do not make it ask all the time', (time) {
    time.finish(phone.profiles.save(displayName: 'Ana'));
    phone.api.onSave = (request, send) async =>
        const SyncAnswer(SyncResult.stale);
    final runner = start(time);
    time.elapse(const Duration(minutes: 5));

    expect(runner.status.phase, SyncPhase.delayed);
    expect(runner.status.waiting, 1);
    expect(questions.length, lessThan(12));
  });

  testInFakeTime('a mistake in the app does not end the sync', (time) {
    phone.api.onSave = (request, send) =>
        throw UnimplementedError('Dinner with Ben');
    final runner = start(time);
    time
      ..finish(phone.profiles.save(displayName: 'Ana'))
      ..elapse(const Duration(seconds: 1));
    expect(runner.status.phase, SyncPhase.delayed);
    expect(console, isNotEmpty);
    expect(
      console,
      everyElement(startsWith('The sync failed [UnimplementedError]')),
    );
    expect(console.join(), isNot(contains('Ben')));

    phone.api.onSave = null;
    time.elapse(const Duration(minutes: 1));
    expect(runner.status.phase, SyncPhase.upToDate);
  });

  group('a rejected change', () {
    SyncRunner startWithRejected(FakeAsync time) {
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT422', 'invalid_payload');
      final runner = start(time);
      time
        ..finish(phone.profiles.save(displayName: 'Refused'))
        ..elapse(const Duration(seconds: 1));
      phone.api.onSave = null;
      return runner;
    }

    const refused = RejectedChange(OutboxKind.profile, ana, 'invalid_payload');

    testInFakeTime('is on the list, and the rest is up to date', (time) {
      final status = startWithRejected(time).status;

      expect(status.phase, SyncPhase.upToDate);
      expect(status.waiting, 0);
      expect(status.rejected, [refused]);
    });

    testInFakeTime('can be tried again', (time) {
      final runner = startWithRejected(time);
      time.finish(runner.retry(refused));

      expect(runner.status.rejected, isEmpty);
      expect(savedProfile(server, ana), ('Refused', null, null));
    });

    testInFakeTime('can be discarded', (time) {
      final runner = startWithRejected(time);
      time.finish(runner.discard(refused));

      expect(runner.status.rejected, isEmpty);
      expect(time.finish(phone.profile()), (null, null, null));
    });

    testInFakeTime('says what goes with it when it is discarded', (time) {
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT409', 'too_many_groups');
      final runner = start(time);
      final trip = time.finish(
        phone.groups.create(
          name: 'Lisbon',
          type: GroupType.trip,
          currency: 'EUR',
          placeholders: ['Tom'],
        ),
      );
      time.elapse(const Duration(seconds: 1));
      phone.api.onSave = null;
      expect(runner.status.waiting, 1);
      final group = runner.status.rejected.single;
      expect(group, RejectedChange(OutboxKind.group, trip, 'too_many_groups'));

      expect(time.finish(runner.countDependent(group)), 1);
      time.finish(runner.discard(group));

      expect(runner.status.waiting, 0);
      expect(runner.status.rejected, isEmpty);
      expect(time.finish(phone.groupsHere()), isEmpty);
      expect(server.requests, isEmpty);
    });
  });

  group('sending everything before a sign-out', () {
    testInFakeTime('needs no server when nothing waits', (time) {
      final runner = start(time);
      time.elapse(const Duration(seconds: 1));
      failure = offline;

      expect(time.finish(runner.sendAll()), nothing);
      expect(questions, hasLength(1));
    });

    testInFakeTime('sends what waits', (time) {
      failure = offline;
      final runner = start(time);
      time
        ..finish(phone.profiles.save(displayName: 'Ana'))
        ..elapse(const Duration(seconds: 30));
      failure = null;

      expect(time.finish(runner.sendAll()), nothing);
      expect(savedProfile(server, ana), ('Ana', null, null));
    });

    testInFakeTime('says how many changes would be lost', (time) {
      failure = offline;
      final runner = start(time);
      time.finish(phone.profiles.save(displayName: 'Ana'));

      expect(time.finish(runner.sendAll()), (waiting: 1, rejected: 0));
    });

    testInFakeTime('counts a rejected change too', (time) {
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT422', 'invalid_payload');
      final runner = start(time);
      time.finish(phone.profiles.save(displayName: 'Ana'));

      expect(time.finish(runner.sendAll()), (waiting: 0, rejected: 1));
    });

    testInFakeTime('also sends a change that is made meanwhile', (time) {
      failure = offline;
      final runner = start(time);
      time
        ..finish(phone.profiles.save(displayName: 'Ana'))
        ..elapse(const Duration(seconds: 1));
      failure = null;
      duration = const Duration(seconds: 1);

      UnsentChanges? left;
      runner.sendAll().then((unsent) => left = unsent);
      time
        ..elapse(const Duration(milliseconds: 1500))
        ..finish(phone.profiles.save(displayName: 'Ana Silva'))
        ..elapse(const Duration(seconds: 8));

      expect(left, nothing);
      expect(savedProfile(server, ana), ('Ana Silva', null, null));
    });

    testInFakeTime('does not wait for the next try after a failure', (time) {
      failure = offline;
      final runner = start(time);
      time.finish(phone.profiles.save(displayName: 'Ana'));
      final start_ = time.elapsed;

      expect(time.finish(runner.sendAll()), (waiting: 1, rejected: 0));
      expect((time.elapsed - start_).inSeconds, 0);
    });

    testInFakeTime('gives up after a while', (time) {
      duration = const Duration(minutes: 1);
      final runner = start(time);
      time.finish(phone.profiles.save(displayName: 'Ana'));
      final start_ = time.elapsed;

      final left = time.finish(
        runner.sendAll(timeLimit: const Duration(seconds: 3)),
      );

      expect(left, (waiting: 1, rejected: 0));
      expect((time.elapsed - start_).inSeconds, lessThanOrEqualTo(4));
    });
  });

  testInFakeTime('after the end nothing happens any more', (time) {
    duration = const Duration(seconds: 5);
    final runner = start(time);
    time
      ..finish(phone.profiles.save(displayName: 'Ana'))
      ..elapse(const Duration(seconds: 1));

    // A sign-out in the middle of a run.
    runner.dispose();
    unawaited(phone.database.close());
    time.elapse(const Duration(minutes: 5));
    expect(time.finish(runner.syncNow().then((_) => true)), isTrue);

    expect(questions, [0]);
    expect(server.requests, isEmpty);
    expect(console, isEmpty);
    expect(time.pendingTimers, isEmpty);
  });

  test('two states are equal when a screen shows the same', () {
    const status = SyncStatus(waiting: 1);
    expect(status, const SyncStatus(waiting: 1));
    expect(status.hashCode, const SyncStatus(waiting: 1).hashCode);
    for (final other in [
      const SyncStatus(),
      const SyncStatus(waiting: 1, phase: SyncPhase.offline),
      const SyncStatus(
        waiting: 1,
        rejected: [RejectedChange(OutboxKind.profile, ana, 'a')],
      ),
      SyncStatus(waiting: 1, lastSync: DateTime(2026)),
    ]) {
      expect(status, isNot(other));
    }
  });
}
