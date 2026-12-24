import 'package:user_app/core/sync/sync_failure.dart';

/// A JSON object, in the form in which it goes to the server and comes back.
typedef Json = Map<String, Object?>;

/// The functions of the server that the sync calls, for one person. Every method that fails throws a
/// [SyncFailure].
///
/// Before each request, and before it returns an answer, it checks that this person is still the one who is
/// signed in. If not, it fails with [SyncProblem.signInAgain].
abstract interface class SyncApi {
  /// What the server has for the person right now.
  Future<SyncOverview> overview();

  /// The next page of what has changed in the group [groupId] since its number [after]. With 0 it starts from
  /// the beginning. Null: the person is not in this group, or it does not exist any more.
  Future<SyncPage?> group(String groupId, {required int after});

  /// Saves one change. The same request can be repeated: it counts only once. It is for the changes in the
  /// outbox and for the functions that work only online.
  Future<SyncAnswer> save(SyncRequest request);
}

/// One change on its way to the server.
class SyncRequest {
  const SyncRequest({
    required this.function,
    required this.opId,
    required this.deviceId,
    required this.seq,
    required this.payload,
  });

  /// The database function that saves it, for example `save_profile`.
  final String function;

  /// Names this change. A repeated request has the same one and gets the same answer.
  final String opId;

  /// The copy of the data that the change was made in.
  final String deviceId;

  /// The number of the change in that copy. It shows the server which of two requests is the newer one.
  final int seq;

  /// What to save. A missing key means "unchanged", null means "clear".
  final Json payload;
}

/// What the server did with a change. The names are those that it uses.
enum SyncResult {
  /// It is saved.
  ok,

  /// Somebody else has deleted the thing.
  gone,

  /// A newer request from this device was there before. This one is not saved.
  stale,
}

/// The answer to a [SyncRequest].
class SyncAnswer {
  const SyncAnswer(this.result, {this.rev});

  factory SyncAnswer.fromJson(Object? json) {
    if (json case {'status': final String status, 'rev': final int? rev}) {
      final result = SyncResult.values.asNameMap()[status];
      if (result != null) return SyncAnswer(result, rev: rev);
    }
    throw const SyncFailure.unknownAnswer();
  }

  final SyncResult result;

  /// The number the row has now, or null for a row without one, like the profile.
  final int? rev;
}

/// What the app asks for first in every sync. The lists are complete: what is missing is gone.
class SyncOverview {
  const SyncOverview({
    required this.epoch,
    required this.me,
    required this.groups,
    required this.friends,
    required this.outgoingRequests,
    required this.incomingRequests,
  });

  factory SyncOverview.fromJson(Object? json) => switch (json) {
    {
      'epoch': final int epoch,
      'me': final Json? me,
      'groups': final List<Object?> groups,
      'friends': final List<Object?> friends,
      'outgoing_requests': final List<Object?> outgoing,
      'incoming_requests': final List<Object?> incoming,
    } =>
      SyncOverview(
        epoch: epoch,
        me: me,
        groups: {
          for (final group in _rows(groups, haveRev: true))
            group['id']! as String: group['rev']! as int,
        },
        friends: _rows(friends),
        outgoingRequests: _rows(outgoing),
        incomingRequests: _rows(incoming),
      ),
    _ => throw const SyncFailure.unknownAnswer(),
  };

  /// It changes only when the data of the server comes from a backup.
  final int epoch;

  /// The profile of the person.
  final Json? me;

  /// The number of every group that the person is active in, by its id. Hidden groups are among them.
  final Map<String, int> groups;

  /// The accepted friends. The `id` of each one names the friendship, not the person.
  final List<Json> friends;

  /// The open requests of the person to others.
  final List<Json> outgoingRequests;

  /// The open requests of others to the person.
  final List<Json> incomingRequests;
}

/// One page of the changes in a group. Its rows have the form of `sync_group` in docs/SYNC_CONTRACT.md.
class SyncPage {
  const SyncPage({
    required this.group,
    required this.members,
    required this.expenses,
    required this.settlements,
    required this.nextAfter,
    required this.hasMore,
  });

  /// Reads the answer to a question for the changes since the number [after].
  factory SyncPage.fromJson(Object? json, {required int after}) =>
      switch (json) {
        {
          'group': final Json group,
          'members': final List<Object?> members,
          'expenses': final List<Object?> expenses,
          'settlements': final List<Object?> settlements,
          'next_after': final int nextAfter,
          'has_more': final bool hasMore,
        }
            // With a page that leads nowhere, the app would ask for ever.
            when nextAfter > after || !hasMore =>
          SyncPage(
            group: _row(group, hasRev: true),
            members: _rows(members, haveRev: true),
            expenses: _rows(expenses, haveRev: true),
            settlements: _rows(settlements, haveRev: true),
            nextAfter: nextAfter,
            hasMore: hasMore,
          ),
        _ => throw const SyncFailure.unknownAnswer(),
      };

  /// The group itself. It comes with every page.
  final Json group;

  /// All its members, also those who left. They come with every page.
  final List<Json> members;

  /// The expenses of this page with their parts, also deleted ones.
  final List<Json> expenses;

  /// The payments of this page.
  final List<Json> settlements;

  /// The number to ask with for the next page, or in the next sync.
  final int nextAfter;

  /// Whether more pages follow right now.
  final bool hasMore;
}

List<Json> _rows(List<Object?> rows, {bool haveRev = false}) => [
  for (final row in rows) _row(row, hasRev: haveRev),
];

/// Checks what the sync itself needs from every row: an id and, in a group, the number of its last change.
Json _row(Object? row, {required bool hasRev}) => switch (row) {
  final Json row when row['id'] is String && (!hasRev || row['rev'] is int) =>
    row,
  _ => throw const SyncFailure.unknownAnswer(),
};
