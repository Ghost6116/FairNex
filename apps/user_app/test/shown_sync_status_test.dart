import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/shown_sync_status.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';

import 'support/fake_sync_status.dart';
import 'support/sync_device.dart';

final _noon = DateTime(2026, 12, 23, 12);

SyncStatus _status(SyncPhase phase, {int waiting = 0, DateTime? lastSync}) =>
    SyncStatus(phase: phase, waiting: waiting, lastSync: lastSync ?? _noon);

void main() {
  /// Starts with [first]. `seen` is everything that a screen shows after that.
  ({FakeSyncStatus sync, List<SyncPhase> seen, ProviderContainer app}) start(
    FakeAsync time,
    SyncStatus first,
  ) {
    final sync = FakeSyncStatus(first);
    final app = ProviderContainer(
      overrides: [currentSyncStatusProvider.overrideWith(() => sync)],
    );
    addTearDown(app.dispose);
    final seen = <SyncPhase>[];
    app.listen(
      shownSyncStatusProvider.select((status) => status.phase),
      (_, phase) => seen.add(phase),
    );
    time.elapse(Duration.zero);
    return (sync: sync, seen: seen, app: app);
  }

  for (final phase in [
    SyncPhase.offline,
    SyncPhase.delayed,
    SyncPhase.upToDate,
  ]) {
    testInFakeTime('a short run does not flash up: ${phase.name}', (time) {
      final (:sync, :seen, app: _) = start(time, _status(phase));

      for (var i = 0; i < 3; i++) {
        sync.show(_status(SyncPhase.syncing));
        time.elapse(const Duration(milliseconds: 900));
        sync.show(_status(phase));
        time.elapse(const Duration(minutes: 1));
      }

      expect(seen, isEmpty);
    });

    testInFakeTime('a long run shows after a second: ${phase.name}', (time) {
      final (:sync, :seen, app: _) = start(time, _status(phase));

      sync.show(_status(SyncPhase.syncing));
      time.elapse(const Duration(milliseconds: 900));
      expect(seen, isEmpty);
      time.elapse(const Duration(milliseconds: 200));
      expect(seen, [SyncPhase.syncing]);

      sync.show(_status(phase));
      time.elapse(Duration.zero);
      expect(seen, [SyncPhase.syncing, phase]);
    });
  }

  testInFakeTime('a new problem shows at once, also in a hidden run', (time) {
    final (:sync, :seen, app: _) = start(time, _status(SyncPhase.offline));

    sync.show(_status(SyncPhase.syncing));
    time.elapse(const Duration(milliseconds: 100));
    sync.show(_status(SyncPhase.signInAgain));
    time.elapse(Duration.zero);

    expect(seen, [SyncPhase.signInAgain]);
  });

  testInFakeTime('a change of the person shows at once that it is on its '
      'way', (time) {
    final (:sync, :seen, app: _) = start(time, _status(SyncPhase.upToDate));

    sync.show(_status(SyncPhase.syncing, waiting: 1));
    time.elapse(Duration.zero);

    expect(seen, [SyncPhase.syncing]);
  });

  testInFakeTime('the number of changes that wait is never held back', (time) {
    final (:sync, seen: _, :app) = start(time, _status(SyncPhase.offline));

    sync.show(_status(SyncPhase.syncing, waiting: 2));
    time.elapse(Duration.zero);

    expect(
      app.read(shownSyncStatusProvider),
      _status(SyncPhase.offline, waiting: 2),
    );
  });

  testInFakeTime('the first sync of the next person is never "All changes '
      'synced"', (time) {
    final (:sync, :seen, app: _) = start(time, _status(SyncPhase.upToDate));

    sync.show(const SyncStatus());
    time.elapse(Duration.zero);

    expect(seen, [SyncPhase.syncing]);
  });

  group('the minutes since the last sync', () {
    /// `minutes` returns what a screen shows now.
    ({
      FakeSyncStatus sync,
      int? Function() minutes,
      void Function(DateTime) setClock,
    })
    startClock(FakeAsync time, SyncStatus first, {DateTime? now}) {
      final sync = FakeSyncStatus(first);
      final clock = time.getClock(now ?? _noon);
      var offset = Duration.zero;
      final app = ProviderContainer(
        overrides: [
          currentSyncStatusProvider.overrideWith(() => sync),
          clockProvider.overrideWithValue(() => clock.now().add(offset)),
        ],
      );
      addTearDown(app.dispose);
      final minutes = app.listen(minutesSinceLastSyncProvider, (_, _) {});
      time.elapse(Duration.zero);
      return (
        sync: sync,
        minutes: minutes.read,
        setClock: (now) => offset = now.difference(clock.now()),
      );
    }

    testInFakeTime('count on by themselves', (time) {
      final (sync: _, :minutes, setClock: _) = startClock(
        time,
        _status(SyncPhase.upToDate),
        now: _noon.add(const Duration(seconds: 50)),
      );

      expect(minutes(), 0);
      time.elapse(const Duration(seconds: 9));
      expect(minutes(), 0);
      time.elapse(const Duration(seconds: 1));
      expect(minutes(), 1);
      time.elapse(const Duration(minutes: 1));
      expect(minutes(), 2);
      time.elapse(const Duration(hours: 2));
      expect(minutes(), 122);
    });

    testInFakeTime('start again with every sync', (time) {
      final (:sync, :minutes, setClock: _) = startClock(
        time,
        _status(SyncPhase.upToDate),
      );
      time.elapse(const Duration(minutes: 5));
      expect(minutes(), 5);

      sync.show(
        _status(
          SyncPhase.upToDate,
          lastSync: _noon.add(const Duration(minutes: 5)),
        ),
      );
      time.elapse(Duration.zero);
      expect(minutes(), 0);
    });

    testInFakeTime('are unknown before the first sync', (time) {
      final (sync: _, :minutes, setClock: _) = startClock(
        time,
        const SyncStatus(phase: SyncPhase.offline),
      );
      expect(minutes(), null);
    });

    testInFakeTime('are never below zero when somebody sets the clock back', (
      time,
    ) {
      final (sync: _, :minutes, :setClock) = startClock(
        time,
        _status(SyncPhase.upToDate),
      );

      setClock(_noon.subtract(const Duration(days: 1)));
      time.elapse(const Duration(minutes: 3));
      expect(minutes(), 0);
    });
  });
}
