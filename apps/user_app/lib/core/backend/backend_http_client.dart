import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart';

/// Sends the requests of the Supabase client, and notices when the server has ended the session.
///
/// Supabase itself throws the session away after every refused renewal, also after too many requests
/// or the page of a proxy. So it does not get to see an answer that says nothing about the session.
class BackendHttpClient extends BaseClient {
  /// Sends everything through [_inner].
  BackendHttpClient(this._inner);

  final Client _inner;
  final _endedSessions = StreamController<String>(sync: true);

  /// The refresh token of every session that the server has ended.
  Stream<String> get endedSessions => _endedSessions.stream;

  /// Without a limit, a dead network would hold up a sign-out for minutes.
  static const _signInTimeout = Duration(seconds: 20);

  /// How long to wait after a renewal that the server put off. Supabase itself would ask again at once.
  static const _pauseTime = Duration(minutes: 1);
  Timer? _pause;

  static const _endCodes = {
    'refresh_token_not_found',
    'session_not_found',
    'user_banned',
    'user_not_found',
  };

  @override
  Future<StreamedResponse> send(BaseRequest request) async {
    if (!request.url.path.contains('/auth/v1/')) return _inner.send(request);

    // Only the renewal is about the session of this device. The same codes also answer somebody
    // else who tries to sign in here.
    final isRenewal =
        request.url.queryParameters['grant_type'] == 'refresh_token';
    if (isRenewal && (_pause?.isActive ?? false)) throw _tryLater(request);

    final response = await _load(request).timeout(_signInTimeout);
    if (isRenewal && response.statusCode >= 400 && response.statusCode < 500) {
      final code = _codeOf(response);
      if (code == null || const [408, 409, 429].contains(response.statusCode)) {
        _pause = Timer(_pauseTime, () {});
        throw _tryLater(request);
      }
      if (request is Request && _endCodes.contains(code)) {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        _endedSessions.add(body['refresh_token']! as String);
      }
    }
    return StreamedResponse(
      ByteStream.fromBytes(response.bodyBytes),
      response.statusCode,
      contentLength: response.contentLength,
      request: request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  Future<Response> _load(BaseRequest request) async =>
      Response.fromStream(await _inner.send(request));

  /// For Supabase this is the same as no connection: it keeps the session and tries again.
  static ClientException _tryLater(BaseRequest request) =>
      ClientException('The session cannot be renewed right now', request.url);

  /// The error code of Supabase Auth, or null when the answer comes from something else.
  static String? _codeOf(Response response) {
    try {
      // Which of the two names it has depends on the version of the server.
      return switch (jsonDecode(utf8.decode(response.bodyBytes))) {
        {'error_code': final String code} => code,
        {'code': final String code} => code,
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  @override
  void close() {
    _pause?.cancel();
    unawaited(_endedSessions.close());
    _inner.close();
  }
}
