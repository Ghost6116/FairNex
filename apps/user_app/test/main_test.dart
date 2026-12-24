import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, Supabase;
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/db/database_store.dart';
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/core/router/app_router.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';
import 'package:user_app/features/auth/presentation/welcome_screen.dart';
import 'package:user_app/features/groups/presentation/groups_screen.dart';
import 'package:user_app/main.dart' as app;

import 'support/auth_device.dart';
import 'support/console.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_auth_server.dart';
import 'support/fake_sync_server.dart';
import 'support/memory_databases.dart';
import 'support/open_app.dart';

void main() {
  testWidgets('the app starts as soon as the sign-in is open', (tester) async {
    final auth = Completer<AuthRepository>();
    final databases = MemoryDatabases();
    final server = FakeSyncServer()..setUpProfile(ana);
    final start = app.startApp(
      (_) => auth.future,
      databases: databases,
      preferences: FakePreferences({}),
      overrides: [server.override],
    );
    await tester.pump();
    expect(find.byType(GroupsScreen), findsNothing);

    auth.complete(FakeAuthRepository(const SignedIn(ana, canSync: true)));
    await start;
    await tester.pumpAndSettle();

    expect(find.byType(GroupsScreen), findsOneWidget);
    expect(databases.calls, ['open $ana']);
  });

  testWidgets('a page says so when the app cannot start', (tester) async {
    final console = <String?>[];
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) => console.add(text);
    await app.startApp(
      (_) => throw StateError('blocked for $anaEmail'),
      preferences: FakePreferences({}),
    );
    debugPrint = debugPrintBefore;
    await tester.pumpAndSettle();

    expect(find.text('FairNex cannot start'), findsOneWidget);
    expect(find.textContaining('needs to save data'), findsOneWidget);
    // Nobody knows who is signed in, so there is nothing to sign out.
    expect(find.text('Sign out'), findsNothing);
    expect(
      console.single,
      allOf(
        startsWith('The app cannot start [StateError]'),
        isNot(contains(anaEmail)),
      ),
    );
  });

  testWidgets('a page says so when the database does not open', (tester) async {
    final databases = MemoryDatabases()
      ..opening = (Future.error(StateError('blocked for $anaEmail'))..ignore());
    final auth = FakeAuthRepository(const SignedIn(ana, canSync: true));
    final console = <String?>[];
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) => console.add(text);

    await openApp(tester, auth: auth, databases: databases);
    debugPrint = debugPrintBefore;

    expect(find.text('FairNex cannot start'), findsOneWidget);
    expect(console.single, isNot(contains(anaEmail)));

    // For example after a sign-out in another tab.
    auth.current = const SignedOut();
    await tester.pumpAndSettle();
    expect(find.text('FairNex cannot start'), findsNothing);
  });

  testWidgets('whoever is stuck with a broken database can sign out', (
    tester,
  ) async {
    final databases = MemoryDatabases()
      ..opening = (Future.error(StateError('broken'))..ignore());
    final auth = FakeAuthRepository(const SignedIn(ana, canSync: true));
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) {};
    await openApp(tester, auth: auth, databases: databases);

    expect(
      find.textContaining('Changes that were not sent yet are lost'),
      findsOneWidget,
    );
    auth.failure = const SignInFailure(SignInProblem.unknown);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.textContaining('That did not work'), findsOneWidget);

    auth.failure = null;
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    debugPrint = debugPrintBefore;

    expect(auth.calls, ['signOut', 'signOut']);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.text('FairNex cannot start'), findsNothing);

    // Whoever comes next gets a new database.
    databases.opening = null;
    auth.current = const SignedIn('fake-user', canSync: true);
    await tester.pumpAndSettle();
    expect(find.text('FairNex cannot start'), findsNothing);
  });

  testWidgets('the app does not wait endlessly for the database', (
    tester,
  ) async {
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) {};
    await openApp(
      tester,
      auth: FakeAuthRepository(const SignedIn(ana, canSync: true)),
      databases: MemoryDatabases()..opening = Completer<void>().future,
    );
    expect(find.text('FairNex cannot start'), findsNothing);

    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    debugPrint = debugPrintBefore;

    expect(find.text('FairNex cannot start'), findsOneWidget);
  });

  testWidgets('that page speaks the chosen language', (tester) async {
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) {};
    await app.startApp(
      (_) => throw StateError('blocked'),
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
    late DatabaseStore databases;

    Future<AuthRepository> openAuth() => app.openAuth(
      databases,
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
      databases = MemoryDatabases();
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

    group('with a database', () {
      late Directory folder;

      List<String> files() => [
        for (final file in folder.listSync()) file.uri.pathSegments.last,
      ];

      /// A new start of the app: nothing is open or locked any more.
      DatabaseStore newStore({
        Duration deleteLimit = const Duration(seconds: 5),
      }) => DeviceDatabaseStore(
        folder: () async => folder,
        deleteLimit: deleteLimit,
      );

      /// Signs Ana in and waits until the app around [auth] has opened her database.
      Future<void> signIn(AuthRepository auth) async {
        final container = ProviderContainer.test(
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            databaseStoreProvider.overrideWithValue(databases),
          ],
        );
        container.listen(currentDatabaseReadyProvider, (_, _) {});
        await auth.confirmCode(email: anaEmail, code: '12345678');
        await pumpEventQueue();
        await container.read(currentDatabaseReadyProvider.future);
      }

      setUp(() {
        folder = Directory.systemTemp.createTempSync('fairnex_db_test');
        addTearDown(() => folder.deleteSync(recursive: true));
        databases = newStore();
      });

      test('a sign-out deletes it', () async {
        final auth = await openAuth();
        await signIn(auth);
        expect(files(), ['fairnex_ana_id.sqlite']);

        await auth.signOut();

        expect(files(), isEmpty);
        expect(notes.values.single, noteOf(null));
      });

      test('a sign-out gets rid of a damaged one', () async {
        File('${folder.path}/fairnex_ana_id.sqlite')
            .writeAsStringSync('Not a database. ' * 500);
        final auth = await openAuth();

        final console = await consoleOf(() async {
          await expectLater(signIn(auth), throwsA(anything));
          await auth.signOut();
        });

        expect(console, contains('The local database cannot be opened'));
        expect(auth.leftover, LeftoverData.none);
        expect(files(), isEmpty);
        expect(notes.values.single, noteOf(null));
      });

      test('the next start deletes what a sign-out could not', () async {
        databases = newStore(deleteLimit: const Duration(milliseconds: 200));
        var auth = await openAuth();
        await auth.confirmCode(email: anaEmail, code: '12345678');
        // Nobody closes this one, like in a browser tab that hangs.
        final stuck = databases.open(ana);
        await stuck.open();

        final console = await consoleOf(() => auth.signOut());

        expect(auth.current, const SignedOut());
        expect(auth.leftover, LeftoverData.inUse);
        expect(console, contains('could not be emptied [TimeoutException]'));
        expect(notes.values.single, noteOf(null, toEmpty: [ana]));
        expect(files(), hasLength(1));

        await stuck.close();
        databases = newStore();
        auth = await restart();
        expect(auth.current, const SignedOut());

        // The app does not wait for it.
        while (notes.values.single != noteOf(null)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(files(), isEmpty);
      });

      test('a session that the server ends leaves it alone', () async {
        final auth = await openAuth();
        await signIn(auth);
        server.answers['token'] = (_) =>
            errorResponse(400, 'refresh_token_not_found');

        try {
          await Supabase.instance.client.auth.refreshSession();
          fail('The server refuses it');
        } on AuthException {
          await pumpEventQueue();
        }

        expect(auth.current, const SignedOut(endedByServer: true));
        expect(files(), ['fairnex_ana_id.sqlite']);
      });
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
