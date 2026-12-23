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

  /// Saves one change. The same request can be repeated: it counts only once.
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

/// What the app asks for first in every sync.
class SyncOverview {
  const SyncOverview({required this.epoch, required this.me});

  factory SyncOverview.fromJson(Object? json) => switch (json) {
    {'epoch': final int epoch, 'me': final Json? me} => SyncOverview(
      epoch: epoch,
      me: me,
    ),
    _ => throw const SyncFailure.unknownAnswer(),
  };

  /// It changes only when the data of the server comes from a backup.
  final int epoch;

  /// The profile of the person.
  final Json? me;
}
