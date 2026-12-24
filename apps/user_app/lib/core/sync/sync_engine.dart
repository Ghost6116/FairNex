import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/core/sync/expense_sync.dart';
import 'package:user_app/core/sync/friend_lists.dart';
import 'package:user_app/core/sync/group_sync.dart';
import 'package:user_app/core/sync/grouped_sync.dart';
import 'package:user_app/core/sync/member_sync.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/payment_sync.dart';
import 'package:user_app/core/sync/profile_sync.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_kind.dart';
import 'package:uuid/uuid.dart';

/// Exchanges the changes of one person with the server, one run at a time.
///
/// The rules and their reasons are in docs/decisions/0004-sync-and-write-path.md, "Rules for the app", and in
/// docs/SYNC_CONTRACT.md, "Orders of events". They also hold when two runs work on the same database at once,
/// as two tabs of a browser could.
class SyncEngine {
  /// Works on the database of the person with the id [ownerId].
  SyncEngine({
    required this._database,
    required this._api,
    required String ownerId,
  }) : _ownerId = ownerId,
       _profile = ProfileSync(_database),
       _groups = GroupSync(_database, ownerId) {
    _inGroups = [
      _groups,
      MemberSync(_database, ownerId),
      ExpenseSync(_database),
      PaymentSync(_database),
    ];
    _kinds = {
      for (final kind in [_profile, ..._inGroups]) kind.kind: kind,
    };
  }

  /// How often in a row the server may answer with an unknown error before a change counts as rejected.
  static const maxTries = 5;

  /// How many changes of one kind may meet the limit of the day in one run. The first ones can be those that
  /// count more than others. After that, probably nothing of this kind gets through today.
  static const _maxOverLimit = 3;

  /// The `lastError` of a change that has to wait for the next day.
  static const _overLimit = 'daily_limit';

  /// The `lastError` of a late change.
  static const _late = 'stale';

  /// The `lastError` of a change that was late once more after the jump.
  static const _lateAgain = 'stale_again';

  final AppDatabase _database;
  final SyncApi _api;
  final String _ownerId;
  final ProfileSync _profile;
  final GroupSync _groups;

  /// The kinds that come with the pages of a group, in the order in which they are saved here.
  late final List<GroupedSync<NumberedRows, Object?>> _inGroups;

  /// Every kind, one for each [OutboxKind].
  late final Map<OutboxKind, SyncKind> _kinds;

  /// Loads and sends until nothing is left to do. Returns what stopped it before that, or null.
  Future<SyncProblem?> run() async {
    try {
      var isEverythingLoaded = true;
      final notAMember = <String>{};
      var overview = await _loadOverview();
      while (true) {
        final (:hasNews, :isDone) = await _send(notAMember);
        // What was sent has kept out the version of the server, with the changes of others in it.
        if (hasNews) overview = await _loadOverview();
        final hasLoaded = overview.open.isNotEmpty;
        if (!await _loadGroups(overview)) isEverythingLoaded = false;

        if (!isDone) return SyncProblem.later;
        // A loaded group can have brought the number that a change was waiting for.
        if (hasNews || hasLoaded) continue;
        return isEverythingLoaded ? null : SyncProblem.later;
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
        if (change?.state == OutboxState.rejected) await _sendAgain(change!);
      });

  Future<void> _sendAgain(OutboxRow rejected) => _write(
    rejected.opId,
    const OutboxCompanion(
      state: Value(OutboxState.waiting),
      tries: Value(0),
      lastError: Value(null),
    ),
  );

  /// Gives up the rejected change of the row [rowId], and every change that [countDependent] counts. The next
  /// run brings what the server has.
  Future<void> discard(OutboxKind kind, String rowId) =>
      _database.transaction(() async {
        final change = await _database.changeOf(kind, rowId);
        if (change?.state != OutboxState.rejected) return;
        final all = [change!, ...await _dependentOf(change)];
        // The last one first: a row goes before what it names.
        for (final change in all.reversed) {
          await _delete(change);
          await _kinds[change.kind]!.discard(change);
        }
      });

  /// How many other changes a [discard] of the row [rowId] takes along, because they name something that the
  /// server never had. The person is asked first.
  Future<int> countDependent(OutboxKind kind, String rowId) =>
      _database.transaction(() async {
        final change = await _database.changeOf(kind, rowId);
        return change == null ? 0 : (await _dependentOf(change)).length;
      });

  /// The changes that can never be sent without [change], each one after what it needs.
  Future<List<OutboxRow>> _dependentOf(OutboxRow change) async {
    final groupId = change.groupId;
    if (groupId == null) return const [];
    final others =
        await (_database.select(_database.outbox)
              ..where(
                (row) =>
                    row.groupId.equals(groupId) &
                    row.opId.equals(change.opId).not(),
              )
              ..orderBy([(row) => OrderingTerm.asc(row.seq)]))
            .get();
    final needs = {
      for (final other in others)
        other: await _kinds[other.kind]!.needsOf(other.rowId),
    };
    final found = [change];
    for (var i = 0; i < found.length; i++) {
      final lost = (kind: found[i].kind, id: found[i].rowId);
      // What the server has can still be named.
      if (await _areOnServer({lost})) continue;
      for (final MapEntry(key: other, value: named) in needs.entries) {
        if (named.contains(lost) && !found.contains(other)) found.add(other);
      }
    }
    return found.sublist(1);
  }

  /// Asks what the server has, and takes over everything except the content of the groups.
  Future<_Overview> _loadOverview() async {
    final before = await _database.transaction(
      () async =>
          (profile: await _profileState(), groups: await _groups.idsOnServer()),
    );
    final overview = await _api.overview();

    final me = overview.me;
    if (me == null || me['id'] != _ownerId) {
      throw const SyncFailure(SyncProblem.signInAgain, 'another_profile');
    }
    if (me['status'] != 'active') {
      throw const SyncFailure(SyncProblem.accountDisabled, 'account_disabled');
    }

    final listed = overview.groups;
    return _database.transaction(() async {
      final isRestored = await _checkEpoch(overview.epoch);
      // The profile has no number that says which version is the newer one. So this one counts only when
      // nothing has waited or changed here since the question. Otherwise the answer can be older than a
      // change that another tab has sent in the meantime. A rejected change has not reached the server.
      final hasWaited =
          before.profile.isWaiting || (await _profileState()) != before.profile;
      if (!hasWaited) await _profile.applyPulled(me);
      await _database.replaceFriends(overview);

      // Only a group that the server had before the question. Another tab may just have created one.
      if (!isRestored) {
        for (final id in before.groups) {
          if (!listed.containsKey(id)) await _groups.removeGone(id);
        }
      }
      await _groups.prepareUnlisted(listed.keys);
      await _groups.noteMissing(listed.keys.toSet());

      final open = <String, int>{};
      for (final MapEntry(key: id, value: rev) in listed.entries) {
        final state = await _groups.loadStateOf(id);
        if (state.cursor < rev || !state.isComplete) open[id] = rev;
      }
      return (epoch: overview.epoch, open: open);
    });
  }

  Future<({bool isWaiting, int lastSeq})> _profileState() async {
    final change = await _database.changeOf(OutboxKind.profile, _ownerId);
    final state = await _syncState();
    return (
      isWaiting: change?.state == OutboxState.waiting,
      lastSeq: state.lastSeq,
    );
  }

  /// Starts again from nothing when the server works with a backup. Its numbers are lower than ours then.
  /// Returns whether that has happened.
  Future<bool> _checkEpoch(int epoch) async {
    final before = (await _syncState()).epoch;
    if (before == epoch) return false;
    await _database
        .update(_database.syncState)
        .write(SyncStateCompanion(epoch: Value(epoch)));
    // The first sync: nothing here comes from the server.
    if (before == null) return false;

    final changes = await _database.select(_database.outbox).get();
    for (final change in changes) {
      await _startAgain(change);
    }
    final needed = {for (final kind in _kinds.keys) kind: <String>{}};
    final open = [
      for (final change in changes) (kind: change.kind, id: change.rowId),
    ];
    while (open.isNotEmpty) {
      final row = open.removeLast();
      if (needed[row.kind]!.add(row.id)) {
        open.addAll(await _kinds[row.kind]!.needsOf(row.id));
      }
    }
    for (final MapEntry(key: kind, value: sync) in _kinds.entries) {
      await sync.forget(except: needed[kind]!);
    }
    return true;
  }

  /// Forgets what the server has said to [change]. It has other data now, and it does not know a request from
  /// after the backup. It can even have refused the change because of that, between two requests of one run.
  Future<void> _startAgain(OutboxRow change) async {
    await _takeBack(change, change.sentOpId);
    if (change.state == OutboxState.rejected) await _sendAgain(change);
  }

  /// Loads the open groups of [overview] and takes them out of it. Returns whether that has worked for all of
  /// them.
  Future<bool> _loadGroups(_Overview overview) async {
    var haveAllWorked = true;
    for (final id in overview.open.keys.toList()) {
      overview.open.remove(id);
      try {
        await _loadGroup(id, overview);
      } on SyncFailure catch (failure) {
        // A group that this app cannot read must not keep out the other ones.
        if (failure.problem != SyncProblem.unknown) rethrow;
        logProblem('A group got an unknown answer', code: failure.code);
        await _groups.noteUnreadable(id);
        haveAllWorked = false;
      }
    }
    return haveAllWorked;
  }

  Future<void> _loadGroup(String groupId, _Overview overview) async {
    var isLoaded = false;
    while (!isLoaded) {
      final (:cursor, isComplete: _) = await _groups.loadStateOf(groupId);
      final page = await _api.group(groupId, after: cursor);
      // Not a member any more. The next overview says so too, and only that one removes the group.
      if (page == null) return _groups.noteFound(groupId);
      if (page.group['id'] != groupId) throw const SyncFailure.unknownAnswer();

      isLoaded = await _database.transaction(() async {
        await _requireEpoch(overview.epoch);
        final state = await _groups.loadStateOf(groupId);
        // The cursor was moved in the meantime. This page may leave a gap.
        if (state.cursor != cursor) return false;
        for (final kind in _inGroups) {
          await kind.applyPage(groupId, page);
        }
        await _groups.moveCursor(groupId, page);
        await _groups.noteFound(groupId);
        if (page.hasMore) return false;
        for (final kind in _inGroups) {
          await kind.afterLoad(groupId);
        }
        return true;
      });
    }
  }

  /// Fails when another tab has seen since that the server has gone back to a backup. The numbers in an answer
  /// from before would be too high for ever.
  Future<void> _requireEpoch(int? epoch) async {
    if ((await _syncState()).epoch != epoch) {
      throw const SyncFailure(SyncProblem.later, 'another_epoch');
    }
  }

  /// Sends what waits: the kinds in their order, and in each one the oldest change first. Nothing is tried
  /// twice. An error that is worth another try later ends it, but not the run.
  ///
  /// The limit of the day is different. Something can count more than all the rest, or it can be the limit
  /// for added friends only. So the other changes still get their chance.
  ///
  /// It has news when the server has saved something, or does not know a group any more. [notAMember] holds the
  /// requests of this run that were refused because of that.
  Future<({bool hasNews, bool isDone})> _send(Set<String> notAMember) async {
    final tried = <String>{};
    final overLimit = <OutboxKind, int>{};
    var hasNews = false;
    while (true) {
      var hasTried = false;
      for (final (:kind, :opId) in await _waiting()) {
        if (tried.contains(opId) || overLimit[kind] == _maxOverLimit) continue;
        final next = await _requestOf(opId);
        if (next == null) continue;
        final (change, epoch, request) = next;
        if (!tried.add(request.opId)) continue;
        hasTried = true;

        final SyncAnswer answer;
        try {
          answer = await _api.save(request);
          if (change.groupId != null && answer.rev == null) {
            throw const SyncFailure.unknownAnswer();
          }
        } on SyncFailure catch (failure) {
          // The next overview decides. If it does not list the group, that goes with everything that waits in
          // it.
          final isOut = failure.code == 'not_a_member';
          final tries = failure.problem == SyncProblem.unknown
              ? change.tries + 1
              : 0;
          final isRejected = switch (failure.problem) {
            SyncProblem.offline ||
            SyncProblem.signInAgain ||
            SyncProblem.accountDisabled => throw failure,
            SyncProblem.later => false,
            SyncProblem.rejected => !isOut,
            SyncProblem.unknown => tries >= maxTries,
          };
          await _noteFailure(
            change,
            request.opId,
            failure,
            tries: tries,
            isRejected: isRejected,
          );
          if (isOut) {
            if (kind == OutboxKind.group) {
              await _removeUnlisted(change.rowId, epoch);
            }
            // Once more only when the person is in the group again. Never round in circles.
            return (hasNews: true, isDone: notAMember.add(request.opId));
          }
          // Not on with the next one: what the person has changed since goes out before it.
          if (isRejected) break;
          if (failure.code == _overLimit) {
            overLimit[kind] = (overLimit[kind] ?? 0) + 1;
            // Both of them count as one, so nothing is left. And an expense can need the new currency of its
            // group.
            if (kind != OutboxKind.group && kind != OutboxKind.payment) {
              continue;
            }
          }
          return (hasNews: hasNews, isDone: false);
        }

        if (answer.result == SyncResult.stale) {
          final stillWaits = await _renumber(change, request.opId);
          // Three times in a row is strange. Do not go round in circles.
          if (stillWaits && change.lastError == _lateAgain) {
            return (hasNews: hasNews, isDone: false);
          }
          // It goes out again before what comes after it: an expense can need the new currency of its group.
          break;
        }
        hasNews = true;
        final hasMore = await _database.transaction(() async {
          await _requireEpoch(epoch);
          await _kinds[change.kind]!.applyAnswer(change, answer);
          return _removeSent(request.opId);
        });
        // What the person has changed since goes out before what comes after it, for the same reason.
        if (hasMore) break;
      }
      if (!hasTried) return (hasNews: hasNews, isDone: overLimit.isEmpty);
    }
  }

  /// Removes the group [groupId] if it has no number here. The server had it once and refuses to make it again,
  /// for example when it was deleted for good before a backup was restored. No overview tells that.
  Future<void> _removeUnlisted(String groupId, int? epoch) =>
      _database.transaction(() async {
        await _requireEpoch(epoch);
        if (!await _groups.areOnServer({groupId})) {
          await _groups.removeGone(groupId);
        }
      });

  /// The kinds and operation ids of what waits, in the order in which it is sent. What has met the limit of
  /// the day already comes after the rest of its kind.
  Future<List<({OutboxKind kind, String opId})>> _waiting() async {
    final outbox = _database.outbox;
    final rows =
        await (_database.selectOnly(outbox)
              ..addColumns([
                outbox.kind,
                outbox.seq,
                outbox.opId,
                outbox.lastError,
              ])
              ..where(outbox.state.equalsValue(OutboxState.waiting)))
            .get();
    final changes = [
      for (final row in rows)
        (
          kind: row.readWithConverter(outbox.kind)!,
          isLast: row.read(outbox.lastError) == _overLimit ? 1 : 0,
          seq: row.read(outbox.seq)!,
          opId: row.read(outbox.opId)!,
        ),
    ];
    changes.sort((a, b) {
      if (a.kind != b.kind) return a.kind.index - b.kind.index;
      return a.isLast != b.isLast ? a.isLast - b.isLast : a.seq - b.seq;
    });
    return [
      for (final (:kind, :opId, isLast: _, seq: _) in changes)
        (kind: kind, opId: opId),
    ];
  }

  /// The request for the change with the name [opId], or the one before it, if that has no answer yet. Null
  /// when it has to wait for something else, or does not wait any more.
  Future<(OutboxRow, int?, SyncRequest)?> _requestOf(String opId) =>
      _database.transaction(() async {
        final change =
            await (_database.select(_database.outbox)..where(
                  (row) =>
                      row.opId.equals(opId) &
                      row.state.equalsValue(OutboxState.waiting),
                ))
                .getSingleOrNull();
        if (change == null) return null;
        final sync = _kinds[change.kind]!;
        final state = await _syncState();
        SyncRequest request(String opId, int seq, Json payload) => SyncRequest(
          function: sync.function,
          opId: opId,
          deviceId: state.deviceId,
          seq: seq,
          payload: payload,
        );

        if (change.sentOpId case final sentOpId?) {
          final payload = jsonDecode(change.sentPayload!) as Json;
          return (
            change,
            state.epoch,
            request(sentOpId, change.sentSeq!, payload),
          );
        }
        if (!await _areOnServer(await sync.needsOf(change.rowId))) return null;
        final payload = await sync.payloadOf(change);
        if (payload == null) return null;
        if (change.fields.isNotEmpty) {
          await _write(
            opId,
            OutboxCompanion(
              sentOpId: Value(opId),
              sentSeq: Value(change.seq),
              sentPayload: Value(jsonEncode(payload)),
            ),
          );
        }
        return (change, state.epoch, request(opId, change.seq, payload));
      });

  /// Whether the server has all [rows], as far as this device knows.
  Future<bool> _areOnServer(Set<RowRef> rows) async {
    for (final kind in _inGroups) {
      final ids = {
        for (final row in rows)
          if (row.kind == kind.kind) row.id,
      };
      if (ids.isNotEmpty && !await kind.areOnServer(ids)) return false;
    }
    return true;
  }

  /// Gives [change] a new name and number, because the server has seen a newer one than that of the request
  /// [opId] from this device. When that did not help the last time, this device takes a new id too.
  ///
  /// Returns false when the person has changed the row again since: that goes out with its own number.
  Future<bool> _renumber(OutboxRow change, String opId) =>
      _database.transaction(() async {
        if (!await _takeBack(change, opId)) return false;
        final isFirst =
            change.lastError != _late && change.lastError != _lateAgain;
        final seq = await _database.jumpAhead(
          asNewDevice: change.lastError == _late,
        );
        await _write(
          opId,
          OutboxCompanion(
            opId: Value(const Uuid().v4()),
            seq: Value(seq),
            tries: const Value(0),
            lastError: Value(isFirst ? _late : _lateAgain),
          ),
        );
        return true;
      });

  /// Notes why the server did not save the request [opId] of [change]. A change that the person has made
  /// since does not get the error.
  Future<void> _noteFailure(
    OutboxRow change,
    String opId,
    SyncFailure failure, {
    required int tries,
    required bool isRejected,
  }) async {
    if (isRejected) {
      logProblem('The server has rejected a change', code: failure.code);
    } else if (failure.problem == SyncProblem.unknown) {
      logProblem('A change got an unknown answer', code: failure.code);
    }
    // Then the server can have saved it all the same, and the request has to be repeated as it was.
    final isUncertain =
        failure.problem == SyncProblem.later ||
        failure.code == SyncFailure.unknownAnswerCode &&
            !isRejected &&
            opId == change.opId;
    await _database.transaction(() async {
      if (!isUncertain) await _takeBack(change, opId);
      await _write(
        opId,
        OutboxCompanion(
          tries: Value(tries),
          lastError: Value(failure.code),
          state: Value(isRejected ? OutboxState.rejected : OutboxState.waiting),
        ),
      );
    });
  }

  static const _nothingSent = OutboxCompanion(
    sentOpId: Value(null),
    sentSeq: Value(null),
    sentPayload: Value(null),
  );

  /// Removes from the outbox what the request [opId] has brought to the server. What the person has changed
  /// since stays. Returns whether there is such a change.
  Future<bool> _removeSent(String opId) async {
    await (_database.delete(
      _database.outbox,
    )..where((row) => row.opId.equals(opId))).go();
    final left = await (_database.update(
      _database.outbox,
    )..where((row) => row.sentOpId.equals(opId))).write(_nothingSent);
    return left > 0;
  }

  /// Lets what was in the request [opId] of [change] wait again, because the server has not saved it. Returns
  /// false when the person has changed the row again since. Then it goes out together with that.
  Future<bool> _takeBack(OutboxRow change, String? opId) async {
    final now = await _database.changeOf(change.kind, change.rowId);
    if (now == null) return false;
    final isNewest = now.opId == opId;
    if (opId != null && now.sentOpId == opId) {
      await _write(
        now.opId,
        _nothingSent.copyWith(
          payload: isNewest
              ? const Value.absent()
              : Value(jsonEncode(now.fields)),
        ),
      );
    }
    return isNewest;
  }

  /// Writes [values] to the change with the name [opId], if it still waits.
  Future<void> _write(String opId, OutboxCompanion values) => (_database.update(
    _database.outbox,
  )..where((row) => row.opId.equals(opId))).write(values);

  /// Removes [change] from the outbox.
  Future<void> _delete(OutboxRow change) => (_database.delete(
    _database.outbox,
  )..where((row) => row.opId.equals(change.opId))).go();

  Future<SyncStateRow> _syncState() =>
      _database.select(_database.syncState).getSingle();
}

/// What is left to load after an overview: the groups with newer changes, by id, with their numbers.
typedef _Overview = ({int epoch, Map<String, int> open});
