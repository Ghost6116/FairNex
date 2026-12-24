import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_kind.dart';
import 'package:uuid/uuid.dart';

/// Exchanges the changes of one person with the server, one run at a time.
///
/// The rules and their reasons are in docs/decisions/0004-sync-and-write-path.md, "Rules for the app". They
/// also hold when two runs work on the same database at once, as two tabs of a browser could.
class SyncEngine {
  /// Works on the database of the person with the id [ownerId]. [kinds] has one entry for each
  /// [OutboxKind].
  SyncEngine({
    required this._database,
    required this._api,
    required this._ownerId,
    required List<SyncKind> kinds,
  }) : _kinds = {for (final kind in kinds) kind.kind: kind};

  /// How often in a row the server may answer with an unknown error before a change counts as rejected.
  static const maxTries = 5;

  /// How far the number of a late change jumps ahead. Nobody makes more changes on one device, so one jump
  /// is enough, however old the backup is that this copy of the data comes from.
  static const _jump = 1000000;

  /// The `lastError` of a late change.
  static const _late = 'stale';

  final AppDatabase _database;
  final SyncApi _api;
  final String _ownerId;
  final Map<OutboxKind, SyncKind> _kinds;

  /// Loads and sends until nothing is left to do. Returns what stopped it before that, or null.
  Future<SyncProblem?> run() async {
    try {
      await _load();
      while (true) {
        final (:hasSent, :isDone) = await _send();
        // What was sent has kept out the version of the server, with the changes of other devices in it.
        if (hasSent) await _load();
        if (!isDone) return SyncProblem.later;
        if (!hasSent) return null;
      }
    } on SyncFailure catch (failure) {
      if (failure.problem != SyncProblem.unknown) return failure.problem;
      logProblem('The sync got an unknown answer', code: failure.code);
      return SyncProblem.later;
    }
  }

  /// Sends the rejected change of the row [rowId] once more with the next run.
  Future<void> retry(OutboxKind kind, String rowId) =>
      _database.transaction(() async {
        final change = await _database.changeOf(kind, rowId);
        if (change?.state != OutboxState.rejected) return;
        await _write(
          change!,
          const OutboxCompanion(
            state: Value(OutboxState.waiting),
            tries: Value(0),
            lastError: Value(null),
          ),
        );
      });

  /// Gives up the rejected change of the row [rowId]. The next run brings what the server has.
  Future<void> discard(OutboxKind kind, String rowId) =>
      _database.transaction(() async {
        final change = await _database.changeOf(kind, rowId);
        if (change?.state != OutboxState.rejected) return;
        await _delete(change!);
        await _kinds[kind]!.discard(rowId);
      });

  Future<void> _load() async {
    final before = await _profileState();
    final overview = await _api.overview();

    final me = overview.me;
    if (me == null || me['id'] != _ownerId) {
      throw const SyncFailure(SyncProblem.signInAgain, 'another_profile');
    }
    if (me['status'] != 'active') {
      throw const SyncFailure(SyncProblem.accountDisabled, 'account_disabled');
    }

    await _database.transaction(() async {
      await _checkEpoch(overview.epoch);
      // The profile has no number that says which version is the newer one. So this one counts only when
      // nothing has waited or changed here since the question. Otherwise the answer can be older than a
      // change that another tab has sent in the meantime. A rejected change has not reached the server.
      final hasWaited = before.isWaiting || (await _profileState()) != before;
      if (!hasWaited) await _kinds[OutboxKind.profile]!.applyPulled(me);
    });
  }

  Future<({bool isWaiting, int lastSeq})> _profileState() =>
      _database.transaction(() async {
        final change = await _database.changeOf(OutboxKind.profile, _ownerId);
        final state = await _database.select(_database.syncState).getSingle();
        return (
          isWaiting: change?.state == OutboxState.waiting,
          lastSeq: state.lastSeq,
        );
      });

  /// Starts again from nothing when the server works with a backup. Its numbers are lower than ours then.
  ///
  /// The first sync also comes through here. There is nothing to forget then: every row has a change.
  Future<void> _checkEpoch(int epoch) async {
    final state = await _database.select(_database.syncState).getSingle();
    if (state.epoch == epoch) return;
    final changes = await _database.select(_database.outbox).get();
    for (final MapEntry(key: kind, value: sync) in _kinds.entries) {
      await sync.forget(
        except: {
          for (final change in changes)
            if (change.kind == kind) change.rowId,
        },
      );
    }
    await _database
        .update(_database.syncState)
        .write(SyncStateCompanion(epoch: Value(epoch)));
  }

  /// Sends what waits. An error that is worth another try later ends it, but not the run.
  Future<({bool hasSent, bool isDone})> _send() async {
    final sent = <String>{};
    var hasSent = false;
    while (true) {
      final next = await _nextRequest(except: sent);
      if (next == null) return (hasSent: hasSent, isDone: true);
      final (change, request) = next;
      sent.add(change.opId);

      final SyncAnswer answer;
      try {
        answer = await _api.save(request);
      } on SyncFailure catch (failure) {
        final tries = failure.problem == SyncProblem.unknown
            ? change.tries + 1
            : 0;
        final isRejected = switch (failure.problem) {
          SyncProblem.offline ||
          SyncProblem.signInAgain ||
          SyncProblem.accountDisabled => throw failure,
          SyncProblem.later => false,
          SyncProblem.rejected => true,
          SyncProblem.unknown => tries >= maxTries,
        };
        await _noteFailure(
          change,
          failure,
          tries: tries,
          isRejected: isRejected,
        );
        if (isRejected) continue;
        return (hasSent: hasSent, isDone: false);
      }

      if (answer.result == SyncResult.stale) {
        final stillWaits = await _renumber(change);
        // Twice in a row is strange. Do not go round in circles.
        if (stillWaits && change.lastError == _late) {
          return (hasSent: hasSent, isDone: false);
        }
        continue;
      }
      hasSent = true;
      await _database.transaction(() async {
        await _delete(change);
        await _kinds[change.kind]!.applyAnswer(change, answer);
      });
    }
  }

  /// The first change that can be sent, without those with an operation id in [except]: the kinds in their
  /// order, and in each one the oldest change first.
  Future<(OutboxRow, SyncRequest)?> _nextRequest({
    required Set<String> except,
  }) => _database.transaction(() async {
    final changes = await (_database.select(
      _database.outbox,
    )..where((row) => row.state.equalsValue(OutboxState.waiting))).get();
    changes.sort(
      (a, b) => a.kind == b.kind
          ? a.seq.compareTo(b.seq)
          : a.kind.index.compareTo(b.kind.index),
    );
    final state = await _database.select(_database.syncState).getSingle();
    for (final change in changes) {
      if (except.contains(change.opId)) continue;
      final sync = _kinds[change.kind]!;
      final payload = await sync.payloadOf(change);
      if (payload == null) continue;
      return (
        change,
        SyncRequest(
          function: sync.function,
          opId: change.opId,
          deviceId: state.deviceId,
          seq: change.seq,
          payload: payload,
        ),
      );
    }
    return null;
  });

  /// Gives [change] a new name and number, because the server has seen a newer one from this device.
  ///
  /// Returns false when the person has changed the row again since: then the answer does not matter.
  Future<bool> _renumber(OutboxRow change) => _database.transaction(
    () async =>
        await _write(
          change,
          OutboxCompanion(
            opId: Value(const Uuid().v4()),
            seq: Value(await _database.nextSeq(step: _jump)),
            tries: const Value(0),
            lastError: const Value(_late),
          ),
        ) >
        0,
  );

  /// Notes why the server did not save [change].
  Future<void> _noteFailure(
    OutboxRow change,
    SyncFailure failure, {
    required int tries,
    required bool isRejected,
  }) async {
    if (isRejected) {
      logProblem('The server has rejected a change', code: failure.code);
    } else if (failure.problem == SyncProblem.unknown) {
      logProblem('A change got an unknown answer', code: failure.code);
    }
    await _write(
      change,
      OutboxCompanion(
        tries: Value(tries),
        lastError: Value(failure.code),
        state: Value(isRejected ? OutboxState.rejected : OutboxState.waiting),
      ),
    );
  }

  /// Writes [values] to [change], if it is still the one that waits. Returns the number of changed rows.
  Future<int> _write(OutboxRow change, OutboxCompanion values) =>
      (_database.update(
        _database.outbox,
      )..where((row) => row.opId.equals(change.opId))).write(values);

  /// Removes [change] from the outbox, if it is still the one that waits.
  Future<void> _delete(OutboxRow change) => (_database.delete(
    _database.outbox,
  )..where((row) => row.opId.equals(change.opId))).go();
}
