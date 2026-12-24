import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';

part 'shown_sync_status.g.dart';

/// The sync status for the screens. It is the same as [CurrentSyncStatus], except that a short run does not
/// flash up: the app looks for news often, and offline it tries again every few seconds.
///
/// What a person has just changed shows at once that it is on its way.
@riverpod
class ShownSyncStatus extends _$ShownSyncStatus {
  static const _shortRun = Duration(seconds: 1);

  @override
  SyncStatus build() {
    final status = ref.watch(currentSyncStatusProvider);
    final before = stateOrNull?.phase;
    final isStillTrue =
        status.phase == SyncPhase.syncing &&
        switch (before) {
          SyncPhase.offline || SyncPhase.delayed => true,
          // Without a last sync, it is another person who has just signed in.
          SyncPhase.upToDate => status.waiting == 0 && status.lastSync != null,
          _ => false,
        };
    if (!isStillTrue) return status;

    final timer = Timer(_shortRun, () => state = status);
    ref.onDispose(timer.cancel);
    return SyncStatus(
      phase: before!,
      waiting: status.waiting,
      rejected: status.rejected,
      lastSync: status.lastSync,
    );
  }
}

/// How many full minutes the last sync is ago. It counts on by itself. Null: there was none since the app was
/// started.
@riverpod
int? minutesSinceLastSync(Ref ref) {
  final lastSync = ref.watch(
    currentSyncStatusProvider.select((status) => status.lastSync),
  );
  if (lastSync == null) return null;

  final age = ref.watch(clockProvider)().difference(lastSync);
  // Somebody has set the clock of the device back.
  final elapsed = age.isNegative ? Duration.zero : age;
  final untilNext =
      const Duration(minutes: 1) -
      Duration(
        microseconds: elapsed.inMicroseconds % Duration.microsecondsPerMinute,
      );
  final timer = Timer(untilNext, ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return elapsed.inMinutes;
}

/// Tells the time. Tests put in a clock of their own.
@riverpod
DateTime Function() clock(Ref ref) => DateTime.now;
