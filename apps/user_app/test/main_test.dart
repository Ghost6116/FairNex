import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/core/router/app_router.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';
import 'package:user_app/features/groups/presentation/groups_screen.dart';
import 'package:user_app/main.dart' as app;

import 'support/auth_device.dart';
import 'support/console.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_auth_server.dart';
import 'support/open_app.dart';

void main() {
  testWidgets('the app starts as soon as the sign-in is open', (tester) async {
    final auth = Completer<AuthRepository>();
    final start = app.startApp(
      () => auth.future,
      preferences: FakePreferences({}),
    );
    await tester.pump();
    expect(find.byType(GroupsScreen), findsNothing);

    auth.complete(
      FakeAuthRepository(const SignedIn('fake-user', canSync: true)),
    );
    await start;
    await tester.pumpAndSettle();

    expect(find.byType(GroupsScreen), findsOneWidget);
  });

  testWidgets('a page says so when the app cannot start', (tester) async {
    final console = <String?>[];
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) => console.add(text);
    await app.startApp(
      () => throw StateError('blocked for $anaEmail'),
      preferences: FakePreferences({}),
    );
    debugPrint = debugPrintBefore;
    await tester.pumpAndSettle();

    expect(find.text('FairNex cannot start'), findsOneWidget);
    expect(find.textContaining('needs to save data'), findsOneWidget);
    expect(
      console.single,
      allOf(
        startsWith('The app cannot start [StateError]'),
        isNot(contains(anaEmail)),
      ),
    );
  });

  testWidgets('that page speaks the chosen language', (tester) async {
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) {};
    await app.startApp(
      () => throw StateError('blocked'),
      preferences: FakePreferences({'language': 'de'}),
    );
    debugPrint = debugPrintBefore;
    await tester.pumpAndSettle();

    expect(find.text('FairNex kann nicht starten'), findsOneWidget);
  });

  // Tests have no settings, like a start without --dart-define-from-file.
  test('main() without an address says what to do', () {
    expect(
      app.main,
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'text',
          contains('config/dev.example.json'),
        ),
      ),
    );
  });

  // Tests cannot run as a release build, where these do their work. So this reads the source.
  test('main() checks its settings and logs errors without their message', () {
    final source = File('lib/main.dart')
        .readAsStringSync()
        .replaceAll(RegExp('//.*'), '');

    expect(
      source,
      contains(
        'checkSupabaseUrl(AppConfig.supabaseUrl, isRelease: kReleaseMode);',
      ),
    );
    expect(source, contains('checkSupabaseKey(AppConfig.supabaseAnonKey);'));
    expect(source, contains('runWithErrorLog(() => startApp(openAuth));'));
  });

  group('the real sign-in', () {
    late FakeAuthServer server;
    late Map<String, String> notes;
    late Map<String, String> encrypted;

    Future<AuthRepository> openAuth() => app.openAuth(
      url: fakeServerUrl,
      publishableKey: 'sb_publishable_made_up',
      httpClient: server.client,
      preferences: FakePreferences(notes),
    );

    /// Ends the app and starts it again with what it has saved.
    Future<AuthRepository> restart() async {
      await pumpEventQueue();
      await Supabase.instance.dispose();
      return openAuth();
    }

    setUp(() {
      server = FakeAuthServer();
      notes = {};
      encrypted = {};
      SharedPreferences.setMockInitialValues({});
      // The library keeps this very map as its storage.
      FlutterSecureStorage.setMockInitialValues(encrypted);
      addTearDown(() => Supabase.instance.dispose());
    });

    test('keeps the session encrypted on a phone, and only there', () async {
      var auth = await openAuth();
      await auth.confirmCode(email: anaEmail, code: '12345678');

      auth = await restart();

      expect(auth.current, const SignedIn(ana, canSync: true));
      expect(auth.email, anaEmail);
      expect(encrypted.values.single, contains('refresh_token'));
      // The files that anybody with a copy of the phone's storage could read.
      final preferences = await SharedPreferences.getInstance();
      final readable = [
        notes,
        for (final key in preferences.getKeys()) preferences.get(key),
      ].join();
      expect(readable, contains(ana));
      expect(readable, isNot(contains('refresh')));
      expect(readable, isNot(contains(anaEmail)));

      await auth.signOut();
      expect(encrypted, isEmpty);
      auth = await restart();
      expect(auth.current, const SignedOut());
    });

    test('notices that the server has ended the session', () async {
      var auth = await openAuth();
      await auth.confirmCode(email: anaEmail, code: '12345678');
      await pumpEventQueue();
      encrypted[encrypted.keys.single] = jsonEncode(
        sessionOf(ana, isExpired: true),
      );
      server.answers['token'] = (_) =>
          errorResponse(400, 'refresh_token_not_found');

      auth = await restart();
      await pumpEventQueue();

      expect(auth.current, const SignedOut(endedByServer: true));
      expect(encrypted, isEmpty);
    });

    test('never writes an address, a code or a token to the console', () async {
      const code = '48151623';
      final console = await consoleOf(() async {
        final auth = await openAuth();
        for (final (name, answer) in [
          ('otp', errorResponse(429, 'over_email_send_rate_limit')),
          ('verify', errorResponse(403, 'otp_expired')),
        ]) {
          server.answers[name] = (_) => answer;
        }
        for (final request in [
          () => auth.requestCode(anaEmail),
          () => auth.confirmCode(email: anaEmail, code: code),
        ]) {
          try {
            await request();
            fail('The server refuses it');
          } on SignInFailure catch (failure, stackTrace) {
            // What a screen could do at most.
            logProblem('Failed', code: '$failure', stackTrace: stackTrace);
          }
        }
        server.answers.clear();
        await auth.confirmCode(email: anaEmail, code: code);
        server.isOffline = true;
        await auth.signOut();
      });

      // The two failures and the sign-out that the server did not hear of.
      expect(console, contains('SignInFailure(tooManyRequests)'));
      expect(console, contains('SignInFailure(wrongOrExpiredCode)'));
      expect(console, contains('The server does not know about a sign-out'));
      for (final secret in [
        'ana',
        '@example.com',
        code,
        'refresh1',
        'signature',
        'publishable',
      ]) {
        expect(console, isNot(contains(secret)), reason: secret);
      }
    });
  });

  testWidgets('a test can replace a part of the app', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const Text('fake')),
      ],
    );
    addTearDown(router.dispose);

    await openApp(
      tester,
      overrides: [appRouterProvider.overrideWithValue(router)],
    );

    expect(find.text('fake'), findsOneWidget);
  });
}
