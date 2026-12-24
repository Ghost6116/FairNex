import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/sync/online_calls.dart';
import 'package:user_app/features/friends/domain/friend.dart';

part 'friend_actions.g.dart';

/// What changes friendships. All of it needs a connection, and the lists change with the sync that follows.
class FriendActions {
  const FriendActions(this._calls);

  final OnlineCalls _calls;

  /// Asks the person with the address [email]. The answer never tells whether it has an account.
  ///
  /// The form checks it with [friendEmailFrom]. The key `invalid_payload` then means that it is the person's
  /// own address.
  Future<OnlineResult> request(String email) async {
    final clean = friendEmailFrom(email);
    if (clean == null) throw ArgumentError('This is no address');
    return _calls.call('request_friend', {'email': clean});
  }

  /// Accepts an incoming request. The key `gone` means that it is not open any more.
  Future<OnlineResult> accept(String requestId) =>
      _calls.call('answer_friend_request', {'id': requestId, 'accept': true});

  /// Declines an incoming request. The other one does not hear of it.
  Future<OnlineResult> decline(String requestId) =>
      _end('answer_friend_request', {'id': requestId, 'accept': false});

  /// Withdraws an outgoing request. If the other one was faster with "Accept", it ends the new friendship.
  Future<OnlineResult> withdraw(String requestId) =>
      _end('remove_friend', {'id': requestId});

  /// Ends a friendship. The key `member_has_balance` means that something is open in the hidden group.
  Future<OnlineResult> remove(String friendshipId) =>
      _end('remove_friend', {'id': friendshipId});

  /// What is gone already is what the person wanted.
  Future<OnlineResult> _end(String function, Map<String, Object?> payload) =>
      _calls.call(function, payload, alreadyDone: {OnlineRefused.gone});
}

/// For the person who uses this device. Null when nobody does, or while the database opens.
@Riverpod(keepAlive: true)
FriendActions? friendActions(Ref ref) =>
    switch (ref.watch(onlineCallsProvider)) {
      null => null,
      final calls => FriendActions(calls),
    };
