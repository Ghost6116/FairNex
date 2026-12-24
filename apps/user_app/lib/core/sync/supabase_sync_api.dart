import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';

/// Calls the functions of the real server.
class SupabaseSyncApi implements SyncApi {
  /// Works for the person with the id [_ownerId] only, whoever is signed in at [_client].
  SupabaseSyncApi(this._client, this._ownerId);

  /// How long one request may take. Without a limit, a dead network would hold up the sync for minutes.
  static const requestLimit = Duration(seconds: 20);

  /// How many expenses and payments one page may have. The server allows no more.
  static const pageSize = 100;

  final SupabaseClient _client;
  final String _ownerId;

  @override
  Future<SyncOverview> overview() async =>
      SyncOverview.fromJson(await _call('sync_overview'));

  @override
  Future<SyncPage?> group(String groupId, {required int after}) async {
    final page = await _call('sync_group', {
      'p_group_id': groupId,
      'p_after': after,
      'p_limit': pageSize,
    });
    return page == null ? null : SyncPage.fromJson(page, after: after);
  }

  @override
  Future<SyncAnswer> save(SyncRequest request) async => SyncAnswer.fromJson(
    await _call(request.function, {
      'p_op_id': request.opId,
      'p_device_id': request.deviceId,
      'p_device_seq': request.seq,
      'p': request.payload,
    }),
  );

  Future<Object?> _call(String function, [Json? parameters]) async {
    try {
      final answer = await _sendRenewed(function, parameters);
      _checkOwner();
      return answer;
    } on SyncFailure {
      rethrow;
    } on PostgrestException catch (error) {
      _checkOwner();
      throw SyncFailure.ofServer(error.code ?? '', error.message);
    } on AuthRetryableFetchException catch (error) {
      final status = error.statusCode;
      throw status == null ? _noAnswer : SyncFailure(SyncProblem.later, status);
    } on AuthException {
      throw _notSignedIn;
    } on Exception {
      // No connection, a time limit, or a certificate of somebody else.
      throw _noAnswer;
    }
  }

  /// When the clock of the device is behind, a session looks valid here longer than at the server. So a
  /// refused one is renewed once.
  Future<Object?> _sendRenewed(String function, Json? parameters) async {
    final auth = _client.auth;
    try {
      return await _send(function, parameters, await auth.getSession());
    } on PostgrestException catch (error) {
      final code = error.code ?? '';
      if (code != '401' && !code.startsWith('PGRST30')) rethrow;
      final renewed = await auth.refreshSession();
      return _send(function, parameters, renewed.session);
    }
  }

  /// The request carries the token of [session] itself. The client would take the one of whoever is signed in
  /// when the request leaves, and in a browser another tab can change that at any moment.
  Future<Object?> _send(String function, Json? parameters, Session? session) {
    if (session == null || session.user.id != _ownerId) throw _notSignedIn;
    // The session of a renewal comes here even when the person has signed out while it ran.
    _checkOwner();
    return _client
        .rpc<Object?>(function, params: parameters)
        .setHeader('Authorization', 'Bearer ${session.accessToken}')
        // This limit also stops the request, but on a phone only when it is connected. The next one always
        // holds.
        .retry(requestTimeout: requestLimit)
        .timeout(requestLimit);
  }

  /// When the owner is no longer signed in, nothing is sent, and no answer counts, not even a refusal.
  void _checkOwner() {
    if (_client.auth.currentUser?.id != _ownerId) throw _notSignedIn;
  }

  static const _notSignedIn = SyncFailure(
    SyncProblem.signInAgain,
    'not_signed_in',
  );
  static const _noAnswer = SyncFailure(SyncProblem.offline, 'no_answer');
}
