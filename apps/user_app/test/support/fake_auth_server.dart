import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart';
import 'package:http/testing.dart';

/// Where the fake server is. Nothing listens there.
const fakeServerUrl = 'http://localhost:54321';

/// The address of a made-up person, whose id is the part before the `@` plus `-id`.
const anaEmail = 'ana@example.com';
const benEmail = 'ben@example.com';
const ana = 'ana-id';
const ben = 'ben-id';

/// Answers like Supabase Auth, without a network.
class FakeAuthServer {
  /// Every request so far.
  final requests = <Request>[];

  /// Other answers than the usual ones, by the last part of the path, for example `verify`.
  final answers = <String, FutureOr<Response> Function(Request)>{};

  /// Without a connection every request fails.
  bool isOffline = false;

  late final Client client = MockClient((request) async {
    requests.add(request);
    if (isOffline) throw ClientException('No connection', request.url);

    final name = request.url.pathSegments.last;
    if (answers[name] case final answer?) return answer(request);
    return switch (name) {
      'otp' => jsonResponse(200, const {}),
      'verify' => jsonResponse(
        200,
        sessionOf(_userOf(bodyOf(request)['email']! as String)),
      ),
      'token' => jsonResponse(
        200,
        sessionOf(_userOf(bodyOf(request)['refresh_token']! as String)),
      ),
      'logout' => Response('', 204),
      _ => throw UnimplementedError(name),
    };
  });

  /// The requests to [name], for example `logout`.
  List<Request> requestsTo(String name) => [
    for (final request in requests)
      if (request.url.pathSegments.last == name) request,
  ];

  /// Both an address and a refresh token start with the name of the person.
  static String _userOf(String text) =>
      '${text.split(RegExp('[@-]')).first}-id';
}

/// What a request carries.
Map<String, Object?> bodyOf(Request request) =>
    jsonDecode(request.body) as Map<String, Object?>;

/// An answer of the server.
Response jsonResponse(int status, Object? body) => Response(
  jsonEncode(body),
  status,
  headers: const {
    'content-type': 'application/json',
    'x-supabase-api-version': '2024-01-01',
  },
);

/// An error of the server. Its text holds an address, as real ones can.
Response errorResponse(int status, String code) =>
    jsonResponse(status, {'code': code, 'message': 'Refused for $anaEmail'});

var _sessions = 0;

/// A new session of [userId] in the form in which Supabase sends and saves it.
Map<String, Object?> sessionOf(String userId, {bool isExpired = false}) {
  final lifetime = Duration(hours: isExpired ? -2 : 1);
  final payload = {
    'sub': userId,
    'exp': DateTime.now().add(lifetime).millisecondsSinceEpoch ~/ 1000,
  };
  final number = ++_sessions;
  return {
    'access_token': [
      'header',
      base64Url.encode(utf8.encode(jsonEncode(payload))).replaceAll('=', ''),
      'signature$number',
    ].join('.'),
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': '$userId-refresh$number',
    'user': {
      'id': userId,
      'aud': 'authenticated',
      'email': '${userId.split('-').first}@example.com',
      'app_metadata': <String, Object?>{},
      'user_metadata': <String, Object?>{},
      'created_at': '2026-01-01T00:00:00Z',
    },
  };
}
