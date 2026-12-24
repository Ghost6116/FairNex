import 'dart:async';
import 'dart:convert';
import 'dart:io' show ConnectionTask, HandshakeException, HttpClient, Socket;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/io_client.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;
import 'package:user_app/core/sync/supabase_sync_api.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';

import 'support/fake_auth_server.dart';

const request = SyncRequest(
  function: 'save_profile',
  opId: 'operation',
  deviceId: 'device',
  seq: 7,
  payload: {'display_name': 'Ana'},
);

const okAnswer = {'status': 'ok', 'rev': null};

const Json overviewAnswer = {
  'epoch': 3,
  'me': {'id': ana},
  'groups': [
    {'id': 'trip', 'rev': 5},
    {'id': 'home', 'rev': 1},
  ],
  'friends': [
    {'id': 'friendship', 'name': 'Ben'},
  ],
  'outgoing_requests': [
    {'id': 'to-lena', 'email': 'lena@example.com'},
  ],
  'incoming_requests': [
    {'id': 'from-cleo', 'name': 'Cleo'},
  ],
};

const Json pageAnswer = {
  'group': {'id': 'trip', 'rev': 5},
  'members': [
    {'id': 'ana-in-trip', 'rev': 1},
  ],
  'expenses': [
    {'id': 'dinner', 'rev': 3},
  ],
  'settlements': [
    {'id': 'payment', 'rev': 4},
  ],
  'next_after': 4,
  'has_more': true,
};

/// The client of Supabase, which sends its requests through [http].
SupabaseClient clientWith(Client http) {
  final client = SupabaseClient(
    fakeServerUrl,
    'sb_publishable_made_up',
    authOptions: const AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: AuthFlowType.implicit,
    ),
    postgrestOptions: const PostgrestClientOptions(schema: 'api'),
    httpClient: http,
  );
  addTearDown(client.dispose);
  return client;
}

void main() {
  late SupabaseClient client;
  late SyncApi api;

  /// The requests to the database, and what they get.
  late List<Request> requests;
  late FutureOr<Response> Function(Request request) answer;

  /// The requests for a new session, and what they get.
  late int renewals;
  late FutureOr<Response> Function() renewal;

  Future<void> signIn(String userId, {bool isExpired = false}) => client.auth
      .setInitialSession(jsonEncode(sessionOf(userId, isExpired: isExpired)));

  setUp(() async {
    requests = [];
    renewals = 0;
    answer = (_) => jsonResponse(200, okAnswer);
    renewal = () => jsonResponse(200, sessionOf(ana));
    client = clientWith(
      MockClient((request) async {
        if (request.url.path.endsWith('/logout')) {
          return Response('', 204, request: request);
        }
        if (request.url.path.startsWith('/auth/v1/')) {
          renewals++;
          return renewal();
        }
        requests.add(request);
        final response = await answer(request);
        // The client looks at the request again.
        return Response.bytes(
          response.bodyBytes,
          response.statusCode,
          headers: response.headers,
          request: request,
        );
      }),
    );
    api = SupabaseSyncApi(client, ana);
    await signIn(ana);
  });

  String tokenOf(Request request) => request.headers['Authorization']!;
  String token() => 'Bearer ${client.auth.currentSession!.accessToken}';

  Matcher failsWith(SyncProblem problem, [String? code]) => throwsA(
    isA<SyncFailure>()
        .having((failure) => failure.problem, 'problem', problem)
        .having((failure) => failure.code, 'code', code ?? anything),
  );

  test('sends a change in the form that the server expects', () async {
    expect((await api.save(request)).result, SyncResult.ok);

    final sent = requests.single;
    expect(sent.url.path, '/rest/v1/rpc/save_profile');
    expect(bodyOf(sent), {
      'p_op_id': 'operation',
      'p_device_id': 'device',
      'p_device_seq': 7,
      'p': {'display_name': 'Ana'},
    });
    expect(tokenOf(sent), token());
  });

  test('reads the overview', () async {
    answer = (_) => jsonResponse(200, overviewAnswer);

    final overview = await api.overview();

    expect(requests.single.url.path, '/rest/v1/rpc/sync_overview');
    expect(overview.epoch, 3);
    expect(overview.me, {'id': ana});
    expect(overview.groups, {'trip': 5, 'home': 1});
    expect(overview.friends, overviewAnswer['friends']);
    expect(overview.outgoingRequests, overviewAnswer['outgoing_requests']);
    expect(overview.incomingRequests, overviewAnswer['incoming_requests']);
  });

  test('reads an overview without anything in it', () async {
    answer = (_) => jsonResponse(200, {
      ...overviewAnswer,
      'me': null,
      for (final list in [
        'groups',
        'friends',
        'outgoing_requests',
        'incoming_requests',
      ])
        list: const <Object?>[],
    });

    final overview = await api.overview();

    expect(overview.me, null);
    expect(overview.groups, isEmpty);
    expect(overview.friends, isEmpty);
    expect(overview.outgoingRequests, isEmpty);
    expect(overview.incomingRequests, isEmpty);
  });

  test('asks for a page of a group and reads it', () async {
    answer = (_) => jsonResponse(200, pageAnswer);

    final page = (await api.group('trip', after: 2))!;

    expect(requests.single.url.path, '/rest/v1/rpc/sync_group');
    expect(bodyOf(requests.single), {
      'p_group_id': 'trip',
      'p_after': 2,
      'p_limit': 100,
    });
    expect(tokenOf(requests.single), token());
    expect(page.group, pageAnswer['group']);
    expect(page.members, pageAnswer['members']);
    expect(page.expenses, pageAnswer['expenses']);
    expect(page.settlements, pageAnswer['settlements']);
    expect((page.nextAfter, page.hasMore), (4, true));
  });

  test('a group of other people has no page', () async {
    answer = (_) => jsonResponse(200, null);

    expect(await api.group('trip', after: 0), null);
  });

  test('the last page can have a lower number than the question', () async {
    // The server works with a backup that is older than the data here.
    answer = (_) => jsonResponse(200, {...pageAnswer, 'has_more': false});

    final page = (await api.group('trip', after: 9))!;

    expect((page.nextAfter, page.hasMore), (4, false));
  });

  group('an answer in another form is not used:', () {
    /// Everything that can be wrong with the value of one key in an object.
    Iterable<Json> brokenForms(Json good, {Set<String> nullable = const {}}) =>
        [
          for (final key in good.keys) ...[
            {...good}..remove(key),
            for (final wrong in [
              if (!nullable.contains(key)) null,
              'text',
              1.5,
              <Object?>['text'],
              <Object?>[null],
              <Object?>[<String, Object?>{}],
              if (good[key] is! bool) true,
              if (good[key] is! int) 7,
            ])
              {...good, key: wrong},
          ],
        ];

    Future<void> expectUnknown(
      Object? body,
      Future<Object?> Function() call,
    ) async {
      answer = (_) => jsonResponse(200, body);
      await expectLater(
        call(),
        failsWith(SyncProblem.unknown, 'unknown_answer'),
        reason: '$body',
      );
    }

    test('the overview', () async {
      for (final body in [
        null,
        7,
        'text',
        const <Object?>[],
        ...brokenForms(overviewAnswer, nullable: {'me'}),
        for (final group in const [
          {'id': 'trip'},
          {'rev': 5},
          {'id': 'trip', 'rev': '5'},
          {'id': 'trip', 'rev': null},
          {'id': 5, 'rev': 5},
        ])
          {
            ...overviewAnswer,
            'groups': [
              {'id': 'home', 'rev': 1},
              group,
            ],
          },
        for (final list in [
          'friends',
          'outgoing_requests',
          'incoming_requests',
        ])
          {
            ...overviewAnswer,
            list: [
              {'id': null},
            ],
          },
      ]) {
        await expectUnknown(body, api.overview);
      }
    });

    test('a page', () async {
      for (final body in [
        7,
        'text',
        const <Object?>[],
        ...brokenForms(pageAnswer),
        for (final row in const [
          {'id': 'x'},
          {'rev': 5},
          {'id': 'x', 'rev': '5'},
          {'id': 5, 'rev': 5},
        ]) ...[
          {...pageAnswer, 'group': row},
          for (final list in ['members', 'expenses', 'settlements'])
            {
              ...pageAnswer,
              list: [row],
            },
        ],
      ]) {
        await expectUnknown(body, () => api.group('trip', after: 0));
      }
    });

    test('a page after which the app would ask the same again', () async {
      for (final after in [4, 5]) {
        await expectUnknown(pageAnswer, () => api.group('trip', after: after));
      }
    });

    test('what became of a change', () async {
      for (final body in [
        null,
        7,
        const <Object?>[],
        const {'status': 'ok'},
        const {'rev': 1},
        const {'status': 'done', 'rev': 1},
        const {'status': null, 'rev': 1},
        const {'status': 'ok', 'rev': '1'},
        const {'status': 'ok', 'rev': 1.5},
      ]) {
        await expectUnknown(body, () => api.save(request));
      }
    });
  });

  group('errors', () {
    test('are sorted by the code in the answer', () async {
      for (final (status, code, message, problem, key) in const [
        (403, 'PT403', 'account_disabled', SyncProblem.accountDisabled, null),
        (422, 'PT422', 'invalid_payload', SyncProblem.rejected, null),
        (429, 'PT429', 'daily_limit', SyncProblem.later, null),
        (403, '42501', 'permission denied', SyncProblem.signInAgain, '42501'),
        (504, 'PGRST003', 'Timed out', SyncProblem.later, 'PGRST003'),
        (404, 'PGRST202', 'No function', SyncProblem.later, 'PGRST202'),
      ]) {
        answer = (_) => jsonResponse(status, {
          'code': code,
          'message': message,
          'details': null,
          'hint': null,
        });

        await expectLater(
          api.save(request),
          failsWith(problem, key ?? message),
          reason: code,
        );
      }
    });

    test('without a code count by their status', () async {
      for (final (status, body, problem) in const [
        (502, '<html>Bad gateway</html>', SyncProblem.later),
        (503, '{"message": "name resolution failed"}', SyncProblem.later),
        (429, '', SyncProblem.later),
        (404, '<html>Not found</html>', SyncProblem.unknown),
        // The sign-in page of a hotel.
        (200, '<html>Welcome, Ana</html>', SyncProblem.offline),
        (200, '{"hello": "Ana"}', SyncProblem.unknown),
      ]) {
        answer = (_) => Response(body, status);

        await expectLater(
          api.save(request),
          failsWith(problem),
          reason: '$status $body',
        );
      }
    });

    test('without an answer mean offline', () async {
      for (final error in [
        ClientException('No connection'),
        const HandshakeException('A certificate of somebody else'),
        TimeoutException('Too slow'),
      ]) {
        answer = (_) => throw error;

        await expectLater(
          api.save(request),
          failsWith(SyncProblem.offline),
          reason: '$error',
        );
      }
    });

    test('also come when the connection is never made', () async {
      // The real client: it cannot stop a request before it is connected.
      final http = HttpClient()
        ..connectionFactory = (_, _, _) async =>
            ConnectionTask.fromSocket(Completer<Socket>().future, () {});
      client = clientWith(IOClient(http));
      await signIn(ana);

      fakeAsync((time) {
        Object? error;
        SupabaseSyncApi(
          client,
          ana,
        ).overview().then<void>((_) {}, onError: (Object e) => error = e);
        time.elapse(SupabaseSyncApi.requestLimit);

        expect(
          error,
          isA<SyncFailure>().having(
            (failure) => failure.problem,
            'problem',
            SyncProblem.offline,
          ),
        );
      });
    });
  });

  group('the session', () {
    /// Every call, with an answer that is fine.
    final calls = <String, (Future<Object?> Function(), Object?)>{
      'the overview': (() => api.overview(), overviewAnswer),
      'a page': (() => api.group('trip', after: 0), pageAnswer),
      'no page': (() => api.group('trip', after: 0), null),
      'a change': (() => api.save(request), okAnswer),
    };

    for (final MapEntry(key: name, value: (call, body)) in calls.entries) {
      test('that is lost or belongs to somebody else sends nothing: '
          '$name', () async {
        await signIn(ben);
        await expectLater(call(), failsWith(SyncProblem.signInAgain));

        await client.auth.signOut(scope: SignOutScope.local);
        await expectLater(call(), failsWith(SyncProblem.signInAgain));

        expect(requests, isEmpty);
      });

      test('that changes during a request makes the answer useless: '
          '$name', () async {
        for (final response in [
          jsonResponse(200, body),
          jsonResponse(422, {'code': 'PT422', 'message': 'invalid_payload'}),
        ]) {
          await signIn(ana);
          answer = (_) async {
            await signIn(ben);
            return response;
          };

          await expectLater(
            call(),
            failsWith(SyncProblem.signInAgain),
            reason: '${response.statusCode}',
          );
        }
      });
    }

    test('that changes just before a request does not lend it another '
        'token', () async {
      final before = token();
      final answer = expectLater(
        api.save(request),
        failsWith(SyncProblem.signInAgain),
      );
      await signIn(ben);
      await answer;

      expect(requests.map(tokenOf), everyElement(before));
    });

    for (final (moment, isExpired) in [('before', true), ('after', false)]) {
      for (final next in [null, ben]) {
        test('sends nothing more when it is renewed $moment a request and '
            '${next == null ? 'the person signs out' : 'somebody else signs in'} '
            'meanwhile', () async {
          await signIn(ana, isExpired: isExpired);
          answer = (_) => jsonResponse(401, const {
            'code': 'PGRST303',
            'message': 'JWT expired',
          });
          final asked = Completer<void>();
          final renewed = Completer<Response>();
          renewal = () {
            asked.complete();
            return renewed.future;
          };

          final failure = expectLater(
            api.save(request),
            failsWith(SyncProblem.signInAgain),
          );
          await asked.future;
          requests.clear();
          await (next == null
              ? client.auth.signOut(scope: SignOutScope.local)
              : signIn(next));
          renewed.complete(jsonResponse(200, sessionOf(ana)));

          await failure;
          expect(requests, isEmpty);
        });
      }
    }

    test('that has expired is renewed first', () async {
      await signIn(ana, isExpired: true);

      await api.save(request);

      expect(renewals, 1);
      expect(tokenOf(requests.single), token());
    });

    test('that cannot be renewed right now means offline', () async {
      await signIn(ana, isExpired: true);
      renewal = () => throw ClientException('No connection');
      await expectLater(api.save(request), failsWith(SyncProblem.offline));

      renewal = () => jsonResponse(503, const <String, Object?>{});
      await expectLater(api.save(request), failsWith(SyncProblem.later));
      expect(requests, isEmpty);
    });

    test('that the server has ended means signing in again', () async {
      await signIn(ana, isExpired: true);
      renewal = () => errorResponse(400, 'refresh_token_not_found');

      await expectLater(api.save(request), failsWith(SyncProblem.signInAgain));
      expect(requests, isEmpty);
    });

    test('is renewed once when the clock of the device is behind', () async {
      final old = token();
      answer = (request) => tokenOf(request) == old
          ? jsonResponse(401, {'code': 'PGRST303', 'message': 'JWT expired'})
          : jsonResponse(200, okAnswer);

      expect((await api.save(request)).result, SyncResult.ok);

      expect(renewals, 1);
      expect(requests, hasLength(2));
      expect(bodyOf(requests.last), bodyOf(requests.first));
    });

    test('is not renewed again and again', () async {
      answer = (_) =>
          jsonResponse(401, {'code': 'PGRST301', 'message': 'Bad key'});

      await expectLater(
        api.save(request),
        failsWith(SyncProblem.signInAgain, 'PGRST301'),
      );

      expect(renewals, 1);
      expect(requests, hasLength(2));
    });
  });
}
