import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_runner.dart';
import 'package:uuid/uuid.dart';

part 'online_calls.g.dart';

/// What came of something that works only with a connection, such as leaving a group.
sealed class OnlineResult {
  const OnlineResult();
}

/// The server has done it.
final class OnlineDone extends OnlineResult {
  const OnlineDone({this.isShown = true});

  /// False: the sync after it has failed. This device can still show what was before, until the next one.
  final bool isShown;

  @override
  bool operator ==(Object other) =>
      other is OnlineDone && other.isShown == isShown;

  @override
  int get hashCode => isShown.hashCode;

  @override
  String toString() => 'OnlineDone(isShown: $isShown)';
}

/// The server cannot be reached. If the connection broke in the middle, it can have happened all the same: the
/// next sync shows it.
final class OnlineNoAnswer extends OnlineResult {
  const OnlineNoAnswer();
}

/// Nothing was done, because something could not be sent or loaded before it. Later it can work.
final class OnlineNotReady extends OnlineResult {
  const OnlineNotReady();
}

/// Nothing was done, and the [key] says why.
final class OnlineRefused extends OnlineResult {
  const OnlineRefused(this.key);

  /// Something newer from this device was there first. It works when the person tries again.
  static const stale = 'stale';

  /// What it was about is not there any more, for example a friend request.
  static const gone = 'gone';

  /// Something in this group is not saved for the others. The person decides about that first.
  static const unsavedChanges = 'unsaved_changes';

  /// An error key of docs/SYNC_CONTRACT.md, one of the three above, or the code of an unknown error.
  final String key;

  @override
  bool operator ==(Object other) => other is OnlineRefused && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => 'OnlineRefused($key)';
}

/// Calls the functions of the server that do not go through the outbox (docs/SYNC_CONTRACT.md, "Online only").
/// They change nothing on this device by themselves: the sync that follows brings the result.
class OnlineCalls {
  OnlineCalls(this._database, this._api, this._runner);

  /// How often the same request goes out when no answer comes.
  static const _tries = 2;

  final AppDatabase _database;
  final SyncApi _api;
  final SyncRunner _runner;

  /// Whether the last call was late (`stale`).
  var _wasLate = false;

  /// Sends and loads everything, then calls [function] with [payload], and syncs again.
  ///
  /// [check] runs after the first sync, when the balances on this device are current. If it returns something,
  /// that is the result, and nothing is called.
  ///
  /// [alreadyDone] are the keys of a refusal that mean: the server has what the person wants already.
  Future<OnlineResult> call(
    String function,
    Json payload, {
    Future<OnlineResult?> Function()? check,
    Set<String> alreadyDone = const {},
  }) async {
    OnlineResult asDone(OnlineResult result, {required bool isShown}) =>
        switch (result) {
          OnlineDone() => OnlineDone(isShown: isShown),
          OnlineRefused(:final key) when alreadyDone.contains(key) =>
            OnlineDone(isShown: isShown),
          _ => result,
        };

    if (await _runner.syncNow() case final problem?) {
      return switch (problem) {
        SyncProblem.offline => const OnlineNoAnswer(),
        SyncProblem.signInAgain => _notSignedIn,
        SyncProblem.accountDisabled => _accountDisabled,
        _ => const OnlineNotReady(),
      };
    }
    if (await check?.call() case final result?) {
      return asDone(result, isShown: true);
    }

    final request = await _database.transaction(() async {
      final seq = await _database.nextSeq();
      final state = await _database.select(_database.syncState).getSingle();
      return SyncRequest(
        function: function,
        opId: const Uuid().v4(),
        deviceId: state.deviceId,
        seq: seq,
        payload: payload,
      );
    });
    final result = await _send(request);
    if (result is OnlineNoAnswer) {
      unawaited(_runner.syncNow());
      return result;
    }

    // Like a late change in the outbox. Without it, a browser with old data would be late thousands of times.
    final isLate = result == const OnlineRefused(OnlineRefused.stale);
    if (isLate) await _database.jumpAhead(asNewDevice: _wasLate);
    _wasLate = isLate;
    return asDone(result, isShown: await _runner.syncNow() == null);
  }

  /// A repeated request has the same operation id, so it never counts twice. It is repeated only here and at
  /// once: later, the answer that the server has kept would not be true any more.
  Future<OnlineResult> _send(SyncRequest request) async {
    for (var i = 0; i < _tries; i++) {
      try {
        final answer = await _api.save(request);
        return switch (answer.result) {
          SyncResult.ok => const OnlineDone(),
          SyncResult.gone => const OnlineRefused(OnlineRefused.gone),
          SyncResult.stale => const OnlineRefused(OnlineRefused.stale),
        };
      } on SyncFailure catch (failure) {
        switch (failure.problem) {
          case SyncProblem.signInAgain:
            return _notSignedIn;
          case SyncProblem.accountDisabled:
            return _accountDisabled;
          case SyncProblem.offline:
          case SyncProblem.later when failure.code != 'daily_limit':
            continue;
          case SyncProblem.later || SyncProblem.rejected || SyncProblem.unknown:
            return OnlineRefused(failure.code);
        }
      }
    }
    return const OnlineNoAnswer();
  }

  static const _notSignedIn = OnlineRefused('not_signed_in');
  static const _accountDisabled = OnlineRefused('account_disabled');
}

/// For the person who uses this device. Null when nobody does, or while the database opens.
@Riverpod(keepAlive: true)
OnlineCalls? onlineCalls(Ref ref) {
  final runner = ref.watch(syncRunnerProvider);
  if (runner == null) return null;
  return forCurrentPerson(
    ref,
    (database, userId) =>
        OnlineCalls(database, ref.watch(syncApiProvider(userId)), runner),
  );
}
