import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:user_app/features/auth/data/supabase_auth_repository.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';

import 'support/auth_device.dart';
import 'support/fake_auth_server.dart';

/// With the real auth client of Supabase and a fake server.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  const signedOut = SignedOut();
  const lockedByServer = SignedOut(endedByServer: true);
  const anaOnline = SignedIn(ana, canSync: true);
  const anaOffline = SignedIn(ana, canSync: false);
  const benOnline = SignedIn(ben, canSync: true);
  final nobody = noteOf(null);

  Future<void> wait([Duration time = const Duration(seconds: 5)]) =>
      Future<void>.delayed(time);

  /// The session of [userId] as an earlier start has saved it.
  String saved(String userId, {bool isExpired = false}) =>
      jsonEncode(sessionOf(userId, isExpired: isExpired));

  /// A device on which Ana has signed in.
  Future<SupabaseAuthRepository> startWithAna(
    AuthDevice device, {
    bool isExpired = false,
  }) async {
    await device.writeNote(ana);
    device.savedSession = saved(ana, isExpired: isExpired);
    return device.start();
  }

  Future<void> signIn(SupabaseAuthRepository repository, String email) =>
      repository.confirmCode(email: email, code: '12345678');

  Matcher failsWith(SignInProblem problem) => throwsA(
    isA<SignInFailure>().having((f) => f.problem, 'problem', problem),
  );

  group('the start', () {
    testOnDevice('on a new device: nobody is signed in', (device) async {
      final repository = await device.start();

      expect(repository.current, signedOut);
      expect(repository.email, isNull);
    });

    testOnDevice('with a session and the same person in the note', (
      device,
    ) async {
      final repository = await startWithAna(device);

      expect(repository.current, anaOnline);
      expect(repository.email, anaEmail);
    });

    testOnDevice('offline with an expired session stays signed in', (
      device,
    ) async {
      device.server.isOffline = true;

      final repository = await startWithAna(device, isExpired: true);
      await wait(const Duration(minutes: 1));

      expect(device.server.requestsTo('token'), isNotEmpty);
      expect(repository.current, anaOnline);
      expect(device.savedSession, isNotNull);
    });

    testOnDevice('with an expired session renews it', (device) async {
      final repository = await startWithAna(device, isExpired: true);
      await wait();

      expect(repository.current, anaOnline);
      expect(device.auth.currentSession!.isExpired, isFalse);
    });

    testOnDevice('without a session opens the data, but cannot sync', (
      device,
    ) async {
      await device.writeNote(ana);

      final repository = await device.start();

      expect(repository.current, anaOffline);
      expect(repository.email, isNull);
    });

    for (final isOffline in [false, true]) {
      testOnDevice(
        'drops a session that survived a sign-out, offline: $isOffline',
        (device) async {
          device
            ..savedSession = saved(ana)
            ..server.isOffline = isOffline;

          final repository = await device.start();
          expect(repository.current, signedOut);
          expect(repository.email, isNull);

          await wait();
          expect(repository.current, signedOut);
          expect(device.savedSession, isNull);
          expect(device.server.requestsTo('logout'), hasLength(1));
          expect(device.emptied, isEmpty);
        },
      );
    }

    testOnDevice('drops a session of somebody else and signs out', (
      device,
    ) async {
      await device.writeNote(ana);
      device.savedSession = saved(ben);

      final repository = await device.start();
      await wait();

      expect(repository.current, signedOut);
      expect(device.savedSession, isNull);
      // Ana's data stays for her next sign-in.
      expect(device.note, nobody);
      expect(device.emptied, isEmpty);
    });

    testOnDevice('works when nothing can be written', (device) async {
      await device.writeNote(ana);
      device
        ..savedSession = saved(ben)
        ..onWriteNote = () => throw StateError('The storage is full');

      final repository = await device.start();
      await wait();

      expect(repository.current, anaOffline);
      expect(device.savedSession, isNull);
    });

    testOnDevice('fails when the note cannot be read, and changes nothing', (
      device,
    ) async {
      await device.writeNote(ana, toEmpty: {ben});
      device
        ..savedSession = saved(ana)
        ..onReadNote = () => throw StateError('out of reach');

      await expectLater(device.start(), throwsStateError);
      await wait();

      expect(device.note, noteOf(ana, toEmpty: [ben]));
      expect(device.savedSession, isNotNull);
      expect(device.server.requestsTo('logout'), isEmpty);
    });

    testOnDevice('waits for the note of a sign-in in another tab', (
      device,
    ) async {
      device.savedSession = saved(ben);
      unawaited(
        wait(const Duration(milliseconds: 500))
            .then((_) => device.writeNote(ben)),
      );

      final repository = await device.start();
      await wait();

      expect(repository.current, benOnline);
      expect(device.savedSession, isNotNull);
      expect(device.server.requestsTo('logout'), isEmpty);
    });
  });

  group('the code', () {
    testOnDevice('is requested for new and known addresses alike', (
      device,
    ) async {
      final repository = await device.start();

      await repository.requestCode(' $anaEmail ');

      final request = device.server.requests.single;
      expect(request.url.path, '/auth/v1/otp');
      // No address to come back to: the mail holds a code and no link.
      expect(request.url.query, isEmpty);
      expect(bodyOf(request), containsPair('email', anaEmail));
      expect(bodyOf(request), containsPair('create_user', true));
      expect(repository.current, signedOut);
    });

    testOnDevice('signs in, and the note comes first', (device) async {
      final repository = await device.start();
      final notes = <Object?>[];
      repository.watch().listen((account) => notes.add((account, device.note)));

      await repository.confirmCode(email: ' $anaEmail ', code: ' 12345678 ');

      final request = device.server.requestsTo('verify').single;
      expect(bodyOf(request), containsPair('type', 'email'));
      expect(bodyOf(request), containsPair('email', anaEmail));
      expect(bodyOf(request), containsPair('token', '12345678'));
      expect(repository.current, anaOnline);
      expect(repository.email, anaEmail);
      await wait();
      expect(notes, [(anaOnline, noteOf(ana))]);
    });

    testOnDevice('keeps the person signed in after a restart', (device) async {
      await signIn(await device.start(), anaEmail);
      await wait();
      device.stop();

      expect((await device.start()).current, anaOnline);
    });

    testOnDevice('is no sign-in when the note cannot be written', (
      device,
    ) async {
      final repository = await device.start();
      device.onWriteNote = () => throw StateError('The storage is full');

      await expectLater(
        signIn(repository, anaEmail),
        failsWith(SignInProblem.unknown),
      );
      await wait();

      expect(repository.current, signedOut);
      expect(device.auth.currentSession, isNull);
      expect(device.savedSession, isNull);
    });

    testOnDevice('of another person does not take the place of the first', (
      device,
    ) async {
      // Ana's data would stay on the device, and nobody would know.
      await device.writeNote(ana);
      final repository = await device.start();

      await expectLater(
        signIn(repository, benEmail),
        failsWith(SignInProblem.anotherPerson),
      );
      await wait();

      expect(repository.current, anaOffline);
      expect(device.savedSession, isNull);
      expect(device.server.requestsTo('logout'), hasLength(1));
      expect(device.note, noteOf(ana));

      await repository.signOut();
      await signIn(repository, benEmail);
      expect(repository.current, benOnline);
      expect(device.emptied, [ana]);
      expect(device.note, noteOf(ben));
    });
  });

  group('a code whose answer comes late', () {
    /// Sends the code of the person with [email]. The answer arrives when the result is called.
    Future<Future<void> Function()> askLate(
      AuthDevice device,
      SupabaseAuthRepository repository,
      String email,
    ) async {
      final answer = Completer<void>();
      device.server.answers['verify'] = (_) async {
        await answer.future;
        return jsonResponse(200, sessionOf('${email.split('@').first}-id'));
      };
      final result = expectLater(
        signIn(repository, email),
        failsWith(SignInProblem.unknown),
      );
      await wait(const Duration(seconds: 1));
      device.server.answers.remove('verify');
      return () async {
        answer.complete();
        await result;
        await wait(const Duration(minutes: 2));
      };
    }

    /// Whose session the server was asked to end, in order.
    List<String?> endedSessions(AuthDevice device) => [
      for (final request in device.server.requestsTo('logout'))
        request.headers['Authorization'],
    ];

    testOnDevice('does not undo a sign-out', (device) async {
      await device.writeNote(ana);
      final repository = await device.start();
      final answer = await askLate(device, repository, anaEmail);
      await repository.signOut();

      await answer();

      expect(repository.current, signedOut);
      expect(device.savedSession, isNull);
      expect(device.auth.currentSession, isNull);
      expect(device.server.requestsTo('logout'), hasLength(1));
      expect(device.note, nobody);
      expect(device.emptied, [ana]);
    });

    testOnDevice('does not take the place of whoever signed in meanwhile', (
      device,
    ) async {
      final repository = await device.start();
      final answer = await askLate(device, repository, anaEmail);
      await signIn(repository, benEmail);
      final sessionOfBen = device.auth.currentSession!;

      await answer();

      expect(repository.current, benOnline);
      expect(repository.email, benEmail);
      expect(device.note, noteOf(ben));
      expect(device.auth.currentSession!.accessToken, sessionOfBen.accessToken);
      expect(device.savedSession, contains(sessionOfBen.refreshToken));
      // The server hears of the end of Ana's session, and of no other.
      expect(endedSessions(device), hasLength(1));
      expect(
        endedSessions(device),
        isNot(contains('Bearer ${sessionOfBen.accessToken}')),
      );
    });

    testOnDevice('signs nobody in after the person has left the page', (
      device,
    ) async {
      final repository = await device.start();
      final answer = await askLate(device, repository, anaEmail);
      repository.cancelSignIn();

      await answer();

      expect(repository.current, signedOut);
      expect(device.savedSession, isNull);
      expect(device.server.requestsTo('logout'), hasLength(1));
      expect(device.note, isNull);
    });

    testOnDevice('leaves somebody signed in who only wanted to sign in again', (
      device,
    ) async {
      final repository = await startWithAna(device);
      final answer = await askLate(device, repository, anaEmail);
      repository.cancelSignIn();

      await answer();

      expect(repository.current, anaOnline);
      expect(device.savedSession, isNotNull);
      expect(device.server.requestsTo('logout'), isEmpty);
    });

    testOnDevice('does not undo a sign-out that begins while the old data is '
        'emptied', (device) async {
      // The answer is there, but the sign-in still waits.
      await device.writeNote(null, toEmpty: {ana});
      device.onEmpty = (_) => wait();
      final repository = await device.start();
      final result = expectLater(
        signIn(repository, anaEmail),
        failsWith(SignInProblem.unknown),
      );
      await wait(const Duration(seconds: 1));
      repository.cancelSignIn();
      await result;
      await wait();

      expect(repository.current, signedOut);
      expect(device.savedSession, isNull);
      expect(device.note, nobody);
    });
  });

  group('a problem of the server becomes', () {
    for (final (problem, answer) in [
      (SignInProblem.invalidEmail, errorResponse(400, 'validation_failed')),
      (SignInProblem.invalidEmail, errorResponse(400, 'email_address_invalid')),
      (
        SignInProblem.tooManyRequests,
        errorResponse(429, 'over_email_send_rate_limit'),
      ),
      (
        SignInProblem.tooManyRequests,
        errorResponse(429, 'over_request_rate_limit'),
      ),
      (SignInProblem.unknown, errorResponse(422, 'otp_disabled')),
      (SignInProblem.unknown, errorResponse(500, 'unexpected_failure')),
      (SignInProblem.unknown, Response('<html>Proxy</html>', 403)),
    ]) {
      testOnDevice('${problem.name} for a request: ${answer.statusCode} '
          '${answer.body.length}', (device) async {
        final repository = await device.start();
        device.server.answers['otp'] = (_) => answer;

        await expectLater(repository.requestCode(anaEmail), failsWith(problem));
      });
    }

    for (final (problem, answer) in [
      (SignInProblem.wrongOrExpiredCode, errorResponse(403, 'otp_expired')),
      (
        SignInProblem.wrongOrExpiredCode,
        errorResponse(400, 'validation_failed'),
      ),
      (
        SignInProblem.tooManyRequests,
        errorResponse(429, 'over_request_rate_limit'),
      ),
      (SignInProblem.unknown, errorResponse(403, 'user_banned')),
      (SignInProblem.unknown, jsonResponse(200, const {})),
    ]) {
      testOnDevice('${problem.name} for a code: ${answer.statusCode} '
          '${answer.body.length}', (device) async {
        final repository = await device.start();
        device.server.answers['verify'] = (_) => answer;

        await expectLater(signIn(repository, anaEmail), failsWith(problem));
        expect(repository.current, signedOut);
        expect(device.note, isNull);
      });
    }

    testOnDevice('offline without a connection', (device) async {
      final repository = await device.start();
      device.server.isOffline = true;

      await expectLater(
        repository.requestCode(anaEmail),
        failsWith(SignInProblem.offline),
      );
      await expectLater(
        signIn(repository, anaEmail),
        failsWith(SignInProblem.offline),
      );
    });

    testOnDevice('offline when no answer comes', (device) async {
      final repository = await device.start();
      device.server.answers['otp'] = (_) => Completer<Response>().future;

      await expectLater(
        repository.requestCode(anaEmail),
        failsWith(SignInProblem.offline),
      );
    });

    test('a text without personal data', () {
      expect(
        '${const SignInFailure(SignInProblem.offline)}',
        'SignInFailure(offline)',
      );
    });
  });

  group('the session cannot be renewed:', () {
    for (final (name, answer) in [
      ('used token', errorResponse(400, 'refresh_token_already_used')),
      ('expired session', errorResponse(400, 'session_expired')),
    ]) {
      testOnDevice('$name keeps the account and stops the sync', (
        device,
      ) async {
        device.server.answers['token'] = (_) => answer;

        final repository = await startWithAna(device, isExpired: true);
        await wait();

        expect(device.auth.currentSession, isNull);
        expect(repository.current, anaOffline);
        expect(device.note, noteOf(ana));
        expect(device.emptied, isEmpty);

        device.stop();
        expect((await device.start()).current, anaOffline);
      });
    }

    for (final (name, answer) in [
      ('a broken server', errorResponse(503, 'session_not_found')),
      ('too many requests', errorResponse(429, 'over_request_rate_limit')),
      ('two renewals at once', errorResponse(409, 'conflict')),
      ('page of a proxy', Response('<html>Sign in to the Wi-Fi</html>', 403)),
    ]) {
      testOnDevice('$name keeps the session, and it is renewed later', (
        device,
      ) async {
        device.server.answers['token'] = (_) => answer;

        final repository = await startWithAna(device, isExpired: true);
        await wait(const Duration(seconds: 50));
        expect(repository.current, anaOnline);
        expect(device.savedSession, isNotNull);

        device.server.answers.clear();
        await wait(const Duration(minutes: 2));
        expect(repository.current, anaOnline);
        expect(device.auth.currentSession!.isExpired, isFalse);
      });
    }

    testOnDevice('after signing in again the sync goes on', (device) async {
      await device.writeNote(ana);
      final repository = await device.start();

      await signIn(repository, anaEmail);

      expect(repository.current, anaOnline);
      expect(device.emptied, isEmpty);
    });
  });

  group('the server has ended the session:', () {
    for (final code in [
      'refresh_token_not_found',
      'session_not_found',
      'user_banned',
      'user_not_found',
    ]) {
      testOnDevice('$code locks the data and keeps it', (device) async {
        final repository = await startWithAna(device);
        device.server.answers['token'] = (_) => errorResponse(400, code);
        final seen = <AccountState>[];
        repository.watch().listen(seen.add);

        await device.auth.refreshSession().then((_) {}, onError: (Object _) {});
        await wait();

        expect(repository.current, lockedByServer);
        expect(seen, [lockedByServer]);
        expect(device.note, noteOf(null, isEndedByServer: true));
        expect(device.savedSession, isNull);

        // It stays locked and still says why, and only the same person gets the data back.
        device.stop();
        final next = await device.start();
        expect(next.current, lockedByServer);
        await signIn(next, anaEmail);
        expect(next.current, anaOnline);
        expect(device.emptied, isEmpty);
      });
    }

    testOnDevice('it is seen at the start', (device) async {
      device.server.answers['token'] = (_) =>
          errorResponse(400, 'refresh_token_not_found');

      final repository = await startWithAna(device, isExpired: true);
      await wait();

      expect(repository.current, lockedByServer);
    });

    testOnDevice('an answer about an older token locks nothing', (
      device,
    ) async {
      final repository = await startWithAna(device);
      final answer = Completer<Response>();
      device.server.answers['token'] = (_) => answer.future;
      unawaited(
        device.auth.refreshSession().then((_) {}, onError: (Object _) {}),
      );
      await wait();

      // Meanwhile another tab has renewed the session.
      await device.auth.recoverSession(saved(ana));
      answer.complete(errorResponse(400, 'refresh_token_not_found'));
      await wait();

      expect(repository.current, anaOnline);
      expect(device.note, noteOf(ana));
    });

    testOnDevice('data that is still to be emptied stays marked', (
      device,
    ) async {
      await device.writeNote(ana, toEmpty: {ben});
      device
        ..savedSession = saved(ana, isExpired: true)
        ..onEmpty = ((_) => throw StateError('The file is in use'))
        ..server.answers['token'] = (_) =>
            errorResponse(400, 'refresh_token_not_found');

      final repository = await device.start();
      await wait();

      expect(repository.current, lockedByServer);
      expect(device.note, noteOf(null, toEmpty: [ben], isEndedByServer: true));
    });

    testOnDevice('the reason is gone after the next sign-in', (device) async {
      device.server.answers['token'] = (_) =>
          errorResponse(400, 'refresh_token_not_found');
      final repository = await startWithAna(device, isExpired: true);
      await wait();

      await signIn(repository, anaEmail);
      await repository.signOut();

      expect(repository.current, signedOut);
    });

    testOnDevice('a refused sign-in of somebody else locks nothing', (
      device,
    ) async {
      final repository = await startWithAna(device);
      device.server.answers['verify'] = (_) =>
          errorResponse(403, 'user_banned');

      await expectLater(
        signIn(repository, benEmail),
        failsWith(SignInProblem.unknown),
      );
      await wait();

      expect(repository.current, anaOnline);
    });

    testOnDevice('the end of a session from another tab locks nothing here', (
      device,
    ) async {
      final repository = await startWithAna(device);
      device.server.answers['token'] = (_) =>
          errorResponse(400, 'refresh_token_not_found');
      await device.auth.recoverSession(saved(ben));

      await device.auth.refreshSession().then((_) {}, onError: (Object _) {});
      await wait();

      expect(repository.current, anaOffline);
      expect(device.note, noteOf(ana));
    });
  });

  group('the sign-out', () {
    testOnDevice('takes its steps in a safe order', (device) async {
      final repository = await startWithAna(device);
      await wait();
      device.steps.clear();
      device.server.answers['logout'] = (request) {
        device.steps.add('server: ${request.url.query}');
        return Response('', 204);
      };
      final seen = <AccountState>[];
      repository.watch().listen(seen.add);

      await repository.signOut();
      await wait();

      expect(device.steps, [
        // One write removes the person and sets the mark.
        'note ${noteOf(null, toEmpty: [ana])}',
        // Neither of the two waits for the server.
        'forget the session',
        'empty $ana',
        'server: scope=local',
        'note $nobody',
      ]);
      expect(seen, [signedOut]);
      expect(device.savedSession, isNull);
      expect(repository.email, isNull);
    });

    for (final (name, prepare) in <(String, void Function(FakeAuthServer))>[
      ('offline', (server) => server.isOffline = true),
      (
        'without an answer',
        (server) =>
            server.answers['logout'] = (_) => Completer<Response>().future,
      ),
      (
        'with a broken server',
        (server) => server.answers['logout'] = (_) => Response('', 502),
      ),
    ]) {
      testOnDevice('works $name', (device) async {
        final repository = await startWithAna(device);
        prepare(device.server);

        await repository.signOut();
        await wait();

        expect(repository.current, signedOut);
        expect(device.savedSession, isNull);
        expect(device.emptied, [ana]);
        expect(device.note, nobody);
      });
    }

    testOnDevice('works without a session', (device) async {
      await device.writeNote(ana);
      final repository = await device.start();

      await repository.signOut();

      expect(repository.current, signedOut);
      expect(device.emptied, [ana]);
    });

    testOnDevice('of nobody does nothing', (device) async {
      final repository = await device.start();

      await repository.signOut();

      expect(device.server.requests, isEmpty);
      expect(device.steps, isEmpty);
    });

    testOnDevice('changes nothing when it cannot be written down', (
      device,
    ) async {
      final repository = await startWithAna(device);
      device.onWriteNote = () => throw StateError('The storage is full');

      await expectLater(repository.signOut(), failsWith(SignInProblem.unknown));
      await wait();

      expect(repository.current, anaOnline);
      expect(device.emptied, isEmpty);
    });

    for (final everywhere in [false, true]) {
      testOnDevice(
        'empties the data although no answer comes, everywhere: $everywhere',
        (device) async {
          final repository = await startWithAna(device);
          device.server.answers['logout'] = (_) => Completer<Response>().future;

          unawaited(
            repository
                .signOut(everywhere: everywhere)
                .then((_) {}, onError: (Object _) {}),
          );
          await wait(const Duration(seconds: 1));

          expect(device.emptied, [ana]);
          expect(device.note, nobody);
        },
      );

      testOnDevice(
        'leaves a new sign-in alone that overtakes it, everywhere: $everywhere',
        (device) async {
          final repository = await startWithAna(device);
          device.server.answers['logout'] = (_) => Completer<Response>().future;
          final signOut = repository
              .signOut(everywhere: everywhere)
              .then((_) {}, onError: (Object _) {});
          await wait();

          await signIn(repository, anaEmail);
          expect(device.emptied, [ana]);
          await signOut;

          // The new data of Ana was not emptied again, and she can still sync.
          expect(device.emptied, [ana]);
          expect(repository.current, anaOnline);
          expect(device.savedSession, isNotNull);
          expect(device.note, noteOf(ana));
        },
      );
    }

    testOnDevice('is still emptying: a new sign-in waits for that', (
      device,
    ) async {
      final repository = await startWithAna(device);
      device.onEmpty = (_) => wait();
      final signOut = repository.signOut();
      await wait(const Duration(seconds: 1));

      await signIn(repository, anaEmail);
      device.steps.add('new data');
      await signOut;
      await wait(const Duration(minutes: 1));

      expect(device.emptied, [ana]);
      expect(device.steps.last, 'new data');
      expect(device.note, noteOf(ana));
    });
  });

  group('the sign-out everywhere', () {
    testOnDevice('ends every session', (device) async {
      final repository = await startWithAna(device);

      await repository.signOut(everywhere: true);

      final scopes = [
        for (final request in device.server.requestsTo('logout'))
          request.url.query,
      ];
      expect(scopes.first, 'scope=global');
      expect(repository.current, signedOut);
      expect(device.emptied, [ana]);
    });

    testOnDevice('empties the data when the other tabs hear of it late', (
      device,
    ) async {
      final repository = await startWithAna(device);
      device
        // Another tab closes the database when the session is gone. The deletion waits 5 seconds for it.
        ..onEmpty = (_) async {
          if (device.savedSession == null) return;
          await wait();
          throw TimeoutException('The database is in use');
        }
        ..server.answers['logout'] = (_) async {
          await wait(const Duration(seconds: 8));
          return Response('', 204);
        };

      await repository.signOut(everywhere: true);

      expect(device.emptied, [ana]);
      expect(device.note, nobody);
    });

    testOnDevice('first renews an expired session', (device) async {
      // The server refuses an expired one, and the library would hide that.
      final repository = await startWithAna(device);
      device.auth.currentSession!.expiresAt = 1;

      await repository.signOut(everywhere: true);

      final names = [
        for (final request in device.server.requests)
          request.url.pathSegments.last,
      ];
      expect(names.indexOf('token'), isNonNegative);
      expect(names.indexOf('token'), lessThan(names.indexOf('logout')));
    });

    testOnDevice('works with a clock that is behind', (device) async {
      final repository = await startWithAna(device);
      final expired = device.auth.currentSession!.accessToken;
      device.server.answers['logout'] = (request) =>
          request.headers['Authorization'] == 'Bearer $expired'
          ? errorResponse(403, 'bad_jwt')
          : Response('', 204);

      await repository.signOut(everywhere: true);

      expect(device.server.requestsTo('token'), hasLength(1));
      expect(repository.current, signedOut);
      expect(device.savedSession, isNull);
    });

    for (final (problem, name, prepare)
        in <(SignInProblem, String, void Function(AuthDevice))>[
          (
            SignInProblem.offline,
            'offline',
            (device) => device.server.isOffline = true,
          ),
          (
            SignInProblem.unknown,
            'refused by the server',
            (device) =>
                device.server.answers['logout'] = (_) =>
                    errorResponse(403, 'session_not_found'),
          ),
          (
            SignInProblem.unknown,
            'without a session',
            (device) => device.savedSession = null,
          ),
        ]) {
      testOnDevice('tells that it did not work: $name', (device) async {
        await device.writeNote(ana);
        device.savedSession = saved(ana);
        prepare(device);
        final repository = await device.start();

        await expectLater(
          repository.signOut(everywhere: true),
          failsWith(problem),
        );
        await wait();

        // This device is signed out all the same.
        expect(repository.current, signedOut);
        expect(device.savedSession, isNull);
        expect(device.emptied, [ana]);
        expect(device.note, nobody);
      });
    }
  });

  group('an interrupted sign-out is finished at the next start, stopped', () {
    final never = Completer<void>().future;

    for (final (name, stopAt) in <(String, void Function(AuthDevice))>[
      ('before the data is empty', (device) => device.onEmpty = (_) => never),
      (
        'before the mark is gone',
        (device) =>
            device.onEmpty = (_) async => device.onWriteNote = () => never,
      ),
    ]) {
      testOnDevice(name, (device) async {
        var repository = await startWithAna(device);
        stopAt(device);
        unawaited(repository.signOut());
        await wait();
        expect(device.note, noteOf(null, toEmpty: [ana]));

        device
          ..stop()
          ..onEmpty = null
          ..onWriteNote = null
          ..steps.clear()
          ..server.answers.clear();
        repository = await device.start();
        await wait();

        expect(device.emptied, [ana]);
        expect(device.note, nobody);
        expect(repository.current, signedOut);
        expect(device.savedSession, isNull);
      });
    }

    testOnDevice('before the saved session is gone', (device) async {
      await device.writeNote(null, toEmpty: {ana});
      device.savedSession = saved(ana);

      final repository = await device.start();
      await wait();

      expect(repository.current, signedOut);
      expect(device.savedSession, isNull);
      expect(device.emptied, [ana]);
      expect(device.note, nobody);
    });

    testOnDevice('and once more when the emptying fails', (device) async {
      await device.writeNote(ben, toEmpty: {ana});
      device
        ..savedSession = saved(ben)
        ..onEmpty = (_) => throw StateError('The file is in use');

      final repository = await device.start();
      await wait();

      expect(repository.current, benOnline);
      expect(device.note, noteOf(ben, toEmpty: [ana]));

      device
        ..stop()
        ..onEmpty = null;
      await device.start();
      await wait();
      expect(device.emptied, [ana]);
      expect(device.note, noteOf(ben));
    });

    testOnDevice('and the same person signs in before that', (device) async {
      await device.writeNote(null, toEmpty: {ana});
      device.onEmpty = (_) => throw StateError('The file is in use');
      final repository = await device.start();
      await wait();
      device
        ..onEmpty = null
        ..steps.clear();

      await signIn(repository, anaEmail);

      // First empty, then sign in. No later start may empty the new data.
      expect(device.steps.first, 'empty $ana');
      expect(device.note, noteOf(ana));
    });
  });

  group('data that is left after a sign-out', () {
    /// What the welcome page is told, starting now.
    List<LeftoverData> watch(SupabaseAuthRepository repository) {
      final seen = <LeftoverData>[];
      repository.watchLeftover().listen(seen.add);
      return seen;
    }

    testOnDevice('is no news when there is none', (device) async {
      final repository = await startWithAna(device);
      final seen = watch(repository);
      device.onEmpty = (_) => wait(const Duration(seconds: 1));

      await repository.signOut();
      await wait(const Duration(minutes: 1));

      expect(repository.leftover, LeftoverData.none);
      expect(seen, isEmpty);
      expect(device.emptied, [ana]);
    });

    for (final everywhere in [false, true]) {
      testOnDevice(
        'is known when the sign-out is complete, and goes when the other tab '
        'is closed, everywhere: $everywhere',
        (device) async {
          final repository = await startWithAna(device);
          final seen = watch(repository);
          var isOpenElsewhere = true;
          device.onEmpty = (_) async {
            await wait();
            if (isOpenElsewhere) throw TimeoutException('in use');
          };

          await repository.signOut(everywhere: everywhere);
          expect(repository.leftover, LeftoverData.inUse);

          await wait(const Duration(minutes: 1));
          expect(repository.leftover, LeftoverData.inUse);
          expect(device.note, noteOf(null, toEmpty: [ana]));

          isOpenElsewhere = false;
          await wait(const Duration(seconds: 15));
          expect(repository.leftover, LeftoverData.none);
          expect(seen, [LeftoverData.inUse, LeftoverData.none]);
          expect(device.emptied, [ana]);
          expect(device.note, nobody);

          // Nothing more happens.
          await wait(const Duration(minutes: 1));
          expect(device.emptied, [ana]);
        },
      );
    }

    testOnDevice('because of another error is no matter of the tabs', (
      device,
    ) async {
      final repository = await startWithAna(device);
      device.onEmpty = (_) => throw StateError('The file is in use');

      await repository.signOut();
      expect(repository.leftover, LeftoverData.notDeleted);

      device.onEmpty = null;
      await wait(const Duration(seconds: 6));
      expect(repository.leftover, LeftoverData.none);
    });

    testOnDevice('from the last time is known after the start', (device) async {
      await device.writeNote(null, toEmpty: {ana, ben});
      device.onEmpty = (userId) => userId == ana
          ? throw StateError('The file is in use')
          : throw TimeoutException('in use');

      final repository = await device.start();
      await wait(const Duration(seconds: 1));
      // The person can do something about this one.
      expect(repository.leftover, LeftoverData.inUse);

      device.onEmpty = (userId) async {
        if (userId == ana) throw StateError('The file is in use');
      };
      await wait(const Duration(seconds: 6));
      expect(repository.leftover, LeftoverData.notDeleted);
      expect(device.note, noteOf(null, toEmpty: [ana]));
    });

    testOnDevice('is deleted by another tab: this one notices', (device) async {
      final repository = await startWithAna(device);
      device.onEmpty = (_) => throw TimeoutException('in use');
      await repository.signOut();
      expect(repository.leftover, LeftoverData.inUse);

      await device.writeNote(null);
      await wait(const Duration(seconds: 6));

      expect(repository.leftover, LeftoverData.none);
      expect(device.emptied, isEmpty);
    });

    testOnDevice('belongs to the person again who comes back', (device) async {
      final repository = await startWithAna(device);
      device.onEmpty = (_) => throw TimeoutException('in use');
      await repository.signOut();

      await signIn(repository, anaEmail);
      expect(repository.leftover, LeftoverData.none);
      expect(device.note, noteOf(ana));

      // No later try may empty it.
      device.onEmpty = null;
      await wait(const Duration(minutes: 1));
      expect(device.emptied, isEmpty);
      expect(repository.current, anaOnline);
    });

    testOnDevice('reaches the console only once', (device) async {
      final repository = await startWithAna(device);
      device.onEmpty = (_) => throw TimeoutException('in use');
      final lines = <String?>[];
      final debugPrintBefore = debugPrint;
      debugPrint = (text, {wrapWidth}) => lines.add(text);

      await repository.signOut();
      await wait(const Duration(minutes: 1));
      debugPrint = debugPrintBefore;

      expect(
        lines.where((line) => line!.contains('could not be emptied')),
        hasLength(1),
      );
    });
  });

  testOnDevice('the start does not wait for an old sign-out', (device) async {
    await device.writeNote(ben, toEmpty: {ana});
    device
      ..savedSession = saved(ben)
      // Something still uses the data of Ana.
      ..onEmpty = (_) => wait();

    final repository = await device.start().timeout(const Duration(seconds: 1));

    expect(repository.current, benOnline);

    unawaited(repository.signOut());
    await wait(const Duration(milliseconds: 100));

    // Ana herself waits. Otherwise it could end in her new data.
    await signIn(repository, anaEmail);
    expect(device.emptied, contains(ana));
    await wait(const Duration(minutes: 1));
    expect(device.emptied, unorderedEquals([ana, ben]));
    expect(device.note, noteOf(ana));
  });

  group('another tab of the same browser', () {
    testOnDevice('signs somebody else in: this tab follows the note', (
      device,
    ) async {
      final repository = await startWithAna(device);

      // Its session arrives before its note.
      await device.auth.recoverSession(saved(ben));
      expect(repository.current, anaOnline);
      expect(repository.email, isNull, reason: 'the address is that of Ben');
      await wait(const Duration(milliseconds: 200));
      expect(repository.current, anaOffline);
      expect(repository.email, isNull);

      await device.writeNote(ben);
      await wait();

      expect(repository.current, benOnline);
      expect(repository.email, benEmail);
      expect(device.auth.currentUser?.id, ben);
      expect(device.savedSession, contains(ben));
      expect(device.server.requestsTo('logout'), isEmpty);
      expect(device.emptied, isEmpty);
    });

    testOnDevice('never writes its note: nobody is signed out', (device) async {
      final repository = await startWithAna(device);

      await device.auth.recoverSession(saved(ben));
      await wait(const Duration(minutes: 1));

      expect(repository.current, anaOffline);
      expect(device.auth.currentUser?.id, ben);
      expect(device.server.requestsTo('logout'), isEmpty);
    });

    /// Comes back to this tab.
    void resume() => binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    testOnDevice('signs out and is closed: this tab deletes the data', (
      device,
    ) async {
      final repository = await startWithAna(device);
      await device.writeNote(null, toEmpty: {ana});

      // The library gets the same event from the other tab, without a request.
      await device.auth.signOut();
      await wait();

      expect(repository.current, signedOut);
      expect(device.server.requestsTo('logout'), hasLength(1));
      expect(device.emptied, [ana]);
      expect(device.note, nobody);
    });

    testOnDevice('signs out and is closed before anybody hears of it: this tab '
        'also ends the session, but later', (device) async {
      final repository = await startWithAna(device);
      await wait();
      await device.writeNote(null, toEmpty: {ana});

      resume();
      await wait(const Duration(seconds: 50));
      expect(repository.current, signedOut);
      expect(device.emptied, [ana]);
      // The other tab may still need it, to sign out all devices.
      expect(device.savedSession, isNotNull);

      await wait(const Duration(seconds: 11));
      expect(device.savedSession, isNull);
      expect(device.auth.currentSession, isNull);
      expect(device.server.requestsTo('logout'), hasLength(1));
    });

    testOnDevice(
      'has signed out, but a third one holds the data: this tab says '
      'so too',
      (device) async {
        final repository = await startWithAna(device);
        device.onEmpty = (_) => throw TimeoutException('in use');
        await device.writeNote(null, toEmpty: {ana});
        await device.auth.signOut();
        await wait(const Duration(seconds: 1));
        expect(repository.leftover, LeftoverData.inUse);

        device.onEmpty = null;
        await wait(const Duration(seconds: 6));
        expect(repository.leftover, LeftoverData.none);
        expect(device.emptied, [ana]);
      },
    );

    testOnDevice('renews the session at the moment of a sign-out: it does not '
        'stay', (device) async {
      final repository = await startWithAna(device);
      await repository.signOut();
      await device.auth.recoverSession(saved(ana));
      expect(device.auth.currentSession, isNotNull);

      await wait(const Duration(seconds: 65));

      expect(repository.current, signedOut);
      expect(device.savedSession, isNull);
      expect(device.auth.currentSession, isNull);
    });

    testOnDevice('signs in and writes its note late: nobody ends the session', (
      device,
    ) async {
      final repository = await startWithAna(device);
      // A session that nobody uses, then the one of the sign-in, just before the minute is over.
      await repository.signOut();
      await device.auth.recoverSession(saved(ana));
      await wait(const Duration(seconds: 55));
      await device.auth.recoverSession(saved(ben));
      await wait(const Duration(seconds: 15));
      await device.writeNote(ben);
      await wait(const Duration(minutes: 2));

      expect(repository.current, benOnline);
      expect(device.savedSession, contains(ben));
    });

    testOnDevice('hears first that the server has ended the session: this tab '
        'says so too', (device) async {
      final repository = await startWithAna(device);
      final seen = <AccountState>[];
      repository.watch().listen(seen.add);

      await device.writeNote(null, isEndedByServer: true);
      await device.auth.signOut();
      await wait();

      expect(repository.current, lockedByServer);
      expect(seen, [lockedByServer]);
    });

    testOnDevice('signed somebody else in, and this one signs out the first', (
      device,
    ) async {
      final repository = await startWithAna(device);
      await device.writeNote(ben);
      await device.auth.recoverSession(saved(ben));

      await repository.signOut();
      await wait();

      expect(device.emptied, [ana]);
      expect(device.server.requestsTo('logout'), isEmpty);
      expect(repository.current, benOnline);
      expect(device.note, noteOf(ben));
    });

    testOnDevice('changed the note while this one was in the background', (
      device,
    ) async {
      final repository = await startWithAna(device);
      await wait();
      await device.writeNote(null);
      await wait();
      expect(repository.current, anaOnline);

      resume();
      await wait(const Duration(milliseconds: 100));

      expect(repository.current, signedOut);
    });
  });

  testOnDevice('a note that cannot be read for a moment changes nothing', (
    device,
  ) async {
    final repository = await startWithAna(device);
    final seen = <AccountState>[];
    repository.watch().listen(seen.add);
    device.onReadNote = () => throw StateError('out of reach');

    await device.auth.refreshSession();
    await wait();

    expect(repository.current, anaOnline);
    expect(seen, isEmpty);
  });
}
