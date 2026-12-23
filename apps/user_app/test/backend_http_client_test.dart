import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:user_app/core/backend/backend_http_client.dart';

import 'support/fake_auth_server.dart';

void main() {
  final refresh = Uri.parse(
    '$fakeServerUrl/auth/v1/token?grant_type=refresh_token',
  );
  const refreshBody = '{"refresh_token": "ana-id-refresh7"}';

  /// Sends one request that gets [answer]. Returns what the client reports.
  Future<List<String>> endedAfter(Response answer, {Uri? url}) async {
    final client = BackendHttpClient(MockClient((_) async => answer));
    final ended = <String>[];
    client.endedSessions.listen(ended.add);

    final received = await client.post(url ?? refresh, body: refreshBody);

    // Whoever asked gets the whole answer.
    expect(received.statusCode, answer.statusCode);
    expect(received.body, answer.body);
    expect(received.headers, answer.headers);
    return ended;
  }

  for (final code in [
    'refresh_token_not_found',
    'session_not_found',
    'user_banned',
    'user_not_found',
  ]) {
    test('$code ends the session', () async {
      expect(await endedAfter(errorResponse(400, code)), ['ana-id-refresh7']);
    });
  }

  test('an older form of the error is understood too', () async {
    final answer = jsonResponse(400, {
      'code': 400,
      'error_code': 'session_not_found',
      'msg': 'made up',
    });

    expect(await endedAfter(answer), ['ana-id-refresh7']);
  });

  for (final (name, answer) in [
    ('a new session', jsonResponse(200, sessionOf(ana))),
    ('a used token', errorResponse(400, 'refresh_token_already_used')),
    // The database behind the server is gone, for example. That says nothing about the session.
    ('a broken server', errorResponse(500, 'session_not_found')),
  ]) {
    test('$name does not end the session', () async {
      final client = BackendHttpClient(MockClient((_) async => answer));
      final ended = <String>[];
      client.endedSessions.listen(ended.add);

      final received = await client.post(refresh, body: refreshBody);

      expect(received.bodyBytes, answer.bodyBytes);
      expect(ended, isEmpty);
    });
  }

  // Supabase would throw the session away after each of these.
  for (final (name, answer) in [
    ('too many requests', errorResponse(429, 'over_request_rate_limit')),
    ('two renewals at once', errorResponse(409, 'conflict')),
    ('a timeout', errorResponse(408, 'request_timeout')),
    ('a gateway', jsonResponse(401, {'message': 'Invalid API key'})),
    ('the page of a proxy', Response('<html>Sign in to the Wi-Fi</html>', 403)),
    ('a list instead of an object', jsonResponse(400, ['session_not_found'])),
    ('an empty answer', Response('', 400)),
    (
      'an answer that is no text',
      Response.bytes(
        const [0xff, 0xfe, 0x00],
        400,
        headers: const {'content-type': 'nonsense'},
      ),
    ),
  ]) {
    test('$name counts as no answer, and the next one waits a minute', () {
      fakeAsync((async) {
        var requests = 0;
        final client = BackendHttpClient(
          MockClient((_) async {
            requests++;
            return answer;
          }),
        );
        final ended = <String>[];
        client.endedSessions.listen(ended.add);
        Object? renew() {
          Object? result;
          unawaited(
            client
                .post(refresh, body: refreshBody)
                .then<void>(
                  (response) => result = response,
                  onError: (Object error) => result = error,
                ),
          );
          async.flushMicrotasks();
          return result;
        }

        expect(renew(), isA<ClientException>());
        async.elapse(const Duration(seconds: 59));
        expect(renew(), isA<ClientException>());
        expect(requests, 1);

        // Everything else goes on.
        unawaited(client.post(Uri.parse('$fakeServerUrl/auth/v1/otp')));
        async.flushMicrotasks();
        expect(requests, 2);

        async.elapse(const Duration(seconds: 1));
        renew();
        expect(requests, 3);
        expect(ended, isEmpty);
        client.close();
      });
    });
  }

  test('only the renewal of a session can end it', () async {
    final answer = errorResponse(403, 'user_banned');

    for (final path in [
      // Somebody else tries to sign in on this device.
      'auth/v1/verify',
      'auth/v1/token?grant_type=pkce',
      'rest/v1/rpc/save_profile',
    ]) {
      expect(
        await endedAfter(answer, url: Uri.parse('$fakeServerUrl/$path')),
        isEmpty,
      );
    }
  });

  test('a sign-in request without an answer fails after 20 seconds', () {
    fakeAsync((async) {
      final client = BackendHttpClient(
        MockClient((_) => Completer<Response>().future),
      );
      Object? error;
      unawaited(
        client
            .post(refresh, body: refreshBody)
            .then<void>(
              (_) {},
              onError: (Object e) {
                error = e;
              },
            ),
      );

      async.elapse(const Duration(seconds: 19));
      expect(error, isNull);
      async.elapse(const Duration(seconds: 1));
      expect(error, isA<TimeoutException>());
    });
  });
}
