import 'dart:async';
import 'dart:math';

import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/core/sync/browser_native.dart'
    if (dart.library.js_interop) 'package:user_app/core/sync/browser_web.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_engine.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_status.dart';

/// Decides when the changes of one person are exchanged with the server, and keeps the [status].
///
/// It runs at once, after every local change, whenever [syncNow] is called, and again after a failure.
class SyncRunner {
  /// Starts for the person with the id [ownerId]. Tests pass their own [random].
  SyncRunner({
    required this._database,
    required SyncApi api,
    required String ownerId,
    Random? random,
  }) : _lockName = 'fairnex_sync_$ownerId',
       _random = random ?? Random(),
       _engine = SyncEngine(database: _database, api: api, ownerId: ownerId) {
    _outboxChanges = _database
        .select(_database.outbox)
        .watch()
        .listen(_onOutbox, onError: _statuses.addError);
    unawaited(syncNow());
  }

  static const _firstPause = Duration(seconds: 2);
  static const _longestPause = Duration(minutes: 1);

  final AppDatabase _database;
  final String _lockName;
  final Random _random;
  final SyncEngine _engine;

  late final StreamSubscription<List<OutboxRow>> _outboxChanges;
  final _statuses = StreamController<SyncStatus>.broadcast();

  /// The run that is going on, and the one that follows it.
  Future<SyncProblem?>? _running;
  Future<SyncProblem?>? _next;

  Timer? _retry;
  var _failures = 0;

  /// The newest change so far. Null until the outbox is read for the first time.
  int? _newestSeq;
  var _isDisposed = false;

  /// What the screens show right now.
  SyncStatus get status => _status;
  var _status = const SyncStatus();

  /// Every later change of [status]. An error means that the local database cannot be read.
  Stream<SyncStatus> get statuses => _statuses.stream;

  /// Sends and loads everything. Complete when that is done or has failed: see [status]. Returns what stopped
  /// it, or null.
  ///
  /// While a run is going on, one more follows it, because the first may be past the latest change already.
  Future<SyncProblem?> syncNow() {
    if (_running case final running?) {
      return _next ??= running.then((_) {
        _next = null;
        // Somebody who waited for the same run may have started the next one already.
        return _running ?? _start();
      });
    }
    return _start();
  }

  /// Sends everything that waits, and waits for that at most [timeLimit]. Returns what the server still does
  /// not have. A sign-out would lose it.
  Future<UnsentChanges> sendAll({
    Duration timeLimit = const Duration(seconds: 10),
  }) async {
    if (await _unsent() case final left when left.waiting == 0) return left;

    final isTimeUp = Completer<void>();
    final timer = Timer(timeLimit, isTimeUp.complete);
    Future<void>? run = syncNow();
    while (run != null && !isTimeUp.isCompleted) {
      await Future.any([run, isTimeUp.future]);
      // A change that was made during the run has asked for one more.
      run = _next ?? _running;
    }
    timer.cancel();
    return _unsent();
  }

  Future<UnsentChanges> _unsent() async {
    final changes = await _database.select(_database.outbox).get();
    final rejected = changes
        .where((change) => change.state == OutboxState.rejected)
        .length;
    return (waiting: changes.length - rejected, rejected: rejected);
  }

  /// "Try again" for a rejected change.
  Future<void> retry(RejectedChange change) async {
    await _engine.retry(change.kind, change.rowId);
    await syncNow();
  }

  /// How many other changes "Discard" takes along, because the server never had what they name. If there are
  /// any, ask the person first.
  Future<int> countDependent(RejectedChange change) =>
      _engine.countDependent(change.kind, change.rowId);

  /// "Discard" for a rejected change: the thing becomes again what it is for the others.
  Future<void> discard(RejectedChange change) async {
    await _engine.discard(change.kind, change.rowId);
    await syncNow();
  }

  /// Stops everything. Call it before the database is closed.
  void dispose() {
    _isDisposed = true;
    _retry?.cancel();
    unawaited(_outboxChanges.cancel());
    unawaited(_statuses.close());
  }

  Future<SyncProblem?> _start() {
    if (_isDisposed) return Future.value(SyncProblem.later);
    _retry?.cancel();
    return _running = _run().whenComplete(() => _running = null);
  }

  Future<SyncProblem?> _run() async {
    _show(phase: SyncPhase.syncing);
    SyncProblem? problem;
    try {
      problem = await withTabLock(_lockName, _engine.run);
    } catch (error, stackTrace) {
      // When the person signs out, the database closes in the middle of a run.
      if (_isDisposed) return SyncProblem.later;
      logProblem(
        'The sync failed',
        code: '${error.runtimeType}',
        stackTrace: stackTrace,
      );
      problem = SyncProblem.later;
    }
    if (_isDisposed) return SyncProblem.later;

    switch (problem) {
      case null:
        _failures = 0;
        _show(phase: SyncPhase.upToDate, lastSync: DateTime.now());
      case SyncProblem.signInAgain:
        _show(phase: SyncPhase.signInAgain);
      case SyncProblem.accountDisabled:
        _show(phase: SyncPhase.accountDisabled);
      case SyncProblem.offline:
        _show(phase: SyncPhase.offline);
        _retryLater();
      case SyncProblem.later || SyncProblem.rejected || SyncProblem.unknown:
        _show(phase: SyncPhase.delayed);
        _retryLater();
    }
    return problem;
  }

  /// Every pause is twice as long as the one before, plus a little chance: after a failure of the server, not
  /// all devices should ask in the same second.
  void _retryLater() {
    final pause = _firstPause * pow(2, min(_failures++, 10));
    final base = pause < _longestPause ? pause : _longestPause;
    _retry = Timer(base * (1 + _random.nextDouble() / 4), syncNow);
  }

  void _onOutbox(List<OutboxRow> changes) {
    final waiting = [
      for (final change in changes)
        if (change.state == OutboxState.waiting) change,
    ];
    _show(
      waiting: waiting.length,
      rejected: [
        for (final change in changes)
          if (change.state == OutboxState.rejected) change.asRejected,
      ],
    );

    // Only what a person has just changed. What the engine numbers again waits for its next try.
    final newest = [
      for (final change in waiting)
        if (change.lastError == null) change.seq,
    ].fold(0, max);
    final known = _newestSeq;
    _newestSeq = max(known ?? 0, newest);
    // The first run is going on already, and it finds what was here at the start.
    if (known != null && newest > known) unawaited(syncNow());
  }

  void _show({
    SyncPhase? phase,
    int? waiting,
    List<RejectedChange>? rejected,
    DateTime? lastSync,
  }) {
    final status = SyncStatus(
      phase: phase ?? _status.phase,
      waiting: waiting ?? _status.waiting,
      rejected: rejected ?? _status.rejected,
      lastSync: lastSync ?? _status.lastSync,
    );
    if (_isDisposed || status == _status) return;
    _status = status;
    _statuses.add(status);
  }
}
