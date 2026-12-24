import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/router/home_shell.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/presentation/profile_setup_screen.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/presentation/email_screen.dart';
import 'package:user_app/features/auth/presentation/welcome_screen.dart';
import 'package:user_app/features/friends/presentation/friends_screen.dart';
import 'package:user_app/features/groups/presentation/groups_screen.dart';

import 'support/accessibility.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_browser.dart';
import 'support/fake_sync_server.dart';
import 'support/memory_databases.dart';
import 'support/open_app.dart';
import 'support/sync_device.dart';

const _mara = SignedIn('fake-user', canSync: true);

const _offline = 'FairNex needs the internet once to load your profile';
const _busy = 'The server is busy';
const _signInAgain = 'Sign in again to load your profile';
const _disabled = 'This account is disabled';
const _setup = 'Set up your profile';

void main() {
  late FakeAuthRepository auth;
  late FakeSyncServer server;

  setUp(() {
    auth = FakeAuthRepository(_mara);
    server = FakeSyncServer();
  });

  Future<void> open(
    WidgetTester tester, {
    String url = '/friends',
    Size size = const Size(390, 844),
    Locale locale = const Locale('en'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) => openApp(
    tester,
    auth: auth,
    server: server,
    url: url,
    size: size,
    locale: locale,
    textScale: textScale,
    brightness: brightness,
  );

  /// Lets the time pass that nobody sees any words in. `pumpAndSettle` would never end while a ring turns.
  Future<void> waitForWords(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));
  }

  GoRouter routerOf(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(Scaffold).first));

  ProfileRepository profilesOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Navigator).first))
          .read(profileRepositoryProvider)!;

  group('somebody who is new', () {
    testWidgets('fills in the profile first and then gets the wanted page', (
      tester,
    ) async {
      await open(tester, url: '/friends?x=1');
      expect(find.byType(ProfileSetupScreen), findsOneWidget);
      expect(find.byType(HomeShell, skipOffstage: false), findsNothing);
      expect(currentUrl(tester), '/profile-setup?from=%2Ffriends%3Fx%3D1');

      // No way around it.
      for (final url in ['/friends?x=1', '/profile-setup?from=/friends?x=1']) {
        routerOf(tester).go(url);
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSetupScreen), findsOneWidget);
      }

      final profiles = profilesOf(tester);
      await profiles.save(displayName: 'Mara');
      await tester.pumpAndSettle();
      expect(find.byType(ProfileSetupScreen), findsOneWidget);
      await profiles.save(defaultCurrency: 'EUR');
      await tester.pumpAndSettle();

      expect(find.byType(FriendsScreen), findsOneWidget);
      expect(currentUrl(tester), '/friends?x=1');
    });

    testWidgets('comes there from the sign-in', (tester) async {
      auth = FakeAuthRepository();
      final browser = FakeBrowser(tester, '/friends');
      await open(tester);
      routerOf(tester).go('/welcome/email?from=%2Ffriends');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'mara@example.com');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '12345678');
      await tester.pumpAndSettle();

      expect(find.byType(ProfileSetupScreen), findsOneWidget);
      expect(currentUrl(tester), '/profile-setup?from=%2Ffriends');
      // The way back leads out of the app, not to a code that is used up.
      for (var i = 0; i < 9 && !browser.hasLeft; i++) {
        expect(find.byType(ProfileSetupScreen), findsOneWidget);
        await browser.back();
      }
      expect(browser.hasLeft, isTrue);
    });

    testWidgets('can leave again', (tester) async {
      await open(tester);

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      // The question of the dialog.
      expect(auth.calls, isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();

      expect(auth.calls, ['signOut']);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(currentUrl(tester), '/welcome');
    });
  });

  for (final (url, target) in [
    ('/profile-setup', '/groups'),
    ('/profile-setup?from=%2Ffriends', '/friends'),
    ('/profile-setup?from=https%3A%2F%2Fexample.com', '/groups'),
    ('/profile-setup?from=%FF', '/groups'),
  ]) {
    testWidgets('$url leads to $target when the profile is there', (
      tester,
    ) async {
      server.setUpProfile('fake-user');
      await open(tester, url: url);

      expect(currentUrl(tester), target);
      expect(find.byType(HomeShell), findsOneWidget);
    });
  }

  testWidgets('a profile on the device is there at once, without a word about '
      'loading', (tester) async {
    final device = SyncDevice(server..setUpProfile('fake-user'), 'fake-user');
    await tester.runAsync(device.engine.run);
    // From now on, the app gets nothing from the server.
    server.answer = Completer<void>().future;
    auth = FakeAuthRepository();
    await openApp(
      tester,
      auth: auth,
      server: server,
      databases: _OneDatabase(device.database),
      url: '/friends',
    );

    auth.current = _mara;
    var frames = 0;
    while (find.byType(FriendsScreen).evaluate().isEmpty) {
      expect(++frames, lessThan(5));
      await tester.pump();
      if (find.byType(HomeShell).evaluate().isEmpty) {
        expect(find.text('Loading your profile'), findsNothing);
      }
    }
    await tester.pumpAndSettle();
    expect(currentUrl(tester), '/friends');
  });

  group('while the server has not sent the profile', () {
    /// Signs out and answers the question. The server never answers here, so sending ends after 10 seconds.
    Future<void> signOut(WidgetTester tester) async {
      await tester.tap(find.text('Sign out'));
      await tester.pump(const Duration(seconds: 11));
      await tester.pump(const Duration(seconds: 1));
      expect(auth.calls, isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
    }

    testWidgets('the page is empty for a moment, then it says what it does', (
      tester,
    ) async {
      server.setUpProfile('fake-user');
      final answer = Completer<void>();
      server.answer = answer.future;
      final handle = tester.ensureSemantics();
      await open(tester, url: '/friends?x=1');

      expect(find.byType(Text), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(HomeShell), findsNothing);

      await waitForWords(tester);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Loading your profile')),
        isSemantics(label: 'Loading your profile', isLiveRegion: true),
      );
      // So a reload and a link in a mail lead to the same page.
      expect(currentUrl(tester), '/friends?x=1');

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FriendsScreen), findsOneWidget);
      expect(currentUrl(tester), '/friends?x=1');
      handle.dispose();
    });

    testWidgets('nobody is sent to an empty profile', (tester) async {
      server.answer = Completer<void>().future;
      await open(tester, url: '/profile-setup?from=%2Ffriends');
      await waitForWords(tester);

      expect(find.text(_setup), findsNothing);
      expect(find.text('Loading your profile'), findsOneWidget);
      expect(currentUrl(tester), '/profile-setup?from=%2Ffriends');
      // The timers of the sync end with the app.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('nobody has to wait for ever', (tester) async {
      server
        ..setUpProfile('fake-user')
        ..answer = Completer<void>().future;
      await open(tester);
      await waitForWords(tester);
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Sign out'), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Loading your profile'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      await signOut(tester);
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    testWidgets('a sign-out says what is lost, also when the database opens '
        'only after that', (tester) async {
      // A change from the last time, which was offline.
      final databases = KeptDatabases();
      server.setUpProfile('fake-user');
      await openApp(tester, auth: auth, server: server, databases: databases);
      server.problem = SyncProblem.offline;
      await profilesOf(tester).save(defaultCurrency: 'CHF');
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());

      // Now another tab holds the database for a while.
      final opening = Completer<void>();
      databases.opening = opening.future;
      await openApp(tester, auth: auth, server: server, databases: databases);
      await tester.pump(const Duration(seconds: 6));
      await tester.tap(find.text('Sign out'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Sending your last changes'), findsOneWidget);
      expect(auth.calls, isEmpty);

      opening.complete();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('1\u00a0change is not in your account yet'),
        findsOneWidget,
      );
      expect(auth.calls, isEmpty);
      await tester.tap(find.text('Sign out anyway'));
      await tester.pumpAndSettle();
      expect(auth.calls, ['signOut']);
    });

    for (final (problem, title) in [
      (SyncProblem.offline, _offline),
      (SyncProblem.later, _busy),
    ]) {
      testWidgets('it says why, tries again by itself and on request: '
          '${problem.name}', (tester) async {
        server
          ..setUpProfile('fake-user')
          ..problem = problem;
        await open(tester);
        await waitForWords(tester);
        expect(find.text(title), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        // It stays while the app tries again by itself.
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text(title), findsOneWidget);
          expect(find.byType(CircularProgressIndicator), findsNothing);
        }

        final answer = Completer<void>();
        server.answer = answer.future;
        await tester.tap(find.text('Try again'));
        await tester.pump();
        expect(find.text(title), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        answer.complete();
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        server.problem = null;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.byType(FriendsScreen), findsOneWidget);
      });
    }

    testWidgets('the page opens by itself when the connection is back', (
      tester,
    ) async {
      server
        ..setUpProfile('fake-user')
        ..problem = SyncProblem.offline;
      await open(tester);
      await waitForWords(tester);

      server.problem = null;
      await tester.pump(const Duration(minutes: 1, seconds: 15));
      await tester.pumpAndSettle();

      expect(find.byType(FriendsScreen), findsOneWidget);
    });

    testWidgets('somebody with a disabled account can only leave', (
      tester,
    ) async {
      server.problem = SyncProblem.accountDisabled;
      await open(tester);
      await waitForWords(tester);

      expect(find.text(_disabled), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await signOut(tester);
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    for (final (size, canSync) in const [
      (Size(390, 844), false),
      (Size(1440, 960), false),
      // The sign-in is still saved, but the server does not accept it.
      (Size(390, 844), true),
      (Size(1440, 960), true),
    ]) {
      final how = '${size.width} px, saved: $canSync';

      /// Opens the first step of the sign-in from the page of this gate.
      Future<void> signInAgain(WidgetTester tester) async {
        auth = FakeAuthRepository(SignedIn('fake-user', canSync: canSync));
        server
          ..setUpProfile('fake-user')
          ..problem = SyncProblem.signInAgain;
        await open(tester, size: size);
        await waitForWords(tester);
        expect(find.text(_signInAgain), findsOneWidget);

        await tester.tap(find.text('Sign in again'));
        await tester.pumpAndSettle();
        expect(find.byType(EmailScreen), findsOneWidget);
        expect(currentUrl(tester), '/welcome/email?from=%2Ffriends');
        expect(auth.calls, isEmpty);
      }

      testWidgets('a lost sign-in leads to the sign-in and back, $how', (
        tester,
      ) async {
        await signInAgain(tester);

        await tester.enterText(find.byType(TextField), 'mara@example.com');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        server.problem = null;
        await tester.enterText(find.byType(TextField), '12345678');
        await tester.pumpAndSettle();

        expect(find.byType(FriendsScreen), findsOneWidget);
        expect(currentUrl(tester), '/friends');
      });

      testWidgets('whoever changes their mind about signing in again comes '
          'back to their page, $how', (tester) async {
        await signInAgain(tester);

        await tester.tap(
          size.width < 1200 ? find.byType(BackButton) : find.text('Not now'),
        );
        await tester.pumpAndSettle();
        await waitForWords(tester);

        expect(find.byType(WelcomeScreen, skipOffstage: false), findsNothing);
        expect(find.text(_signInAgain), findsOneWidget);
        expect(currentUrl(tester), '/friends');
      });
    }

    testWidgets('only somebody who is signed in can say "Not now"', (
      tester,
    ) async {
      auth = FakeAuthRepository();
      await open(tester, url: '/welcome/email', size: const Size(1440, 960));

      expect(find.byType(EmailScreen), findsOneWidget);
      expect(find.text('Not now'), findsNothing);
    });
  });

  testWidgets('a lost sign-in does not close the pages of the person', (
    tester,
  ) async {
    server.setUpProfile('fake-user');
    await open(tester);

    server.problem = SyncProblem.signInAgain;
    auth.current = const SignedIn('fake-user', canSync: false);
    await tester.pumpAndSettle();
    expect(find.byType(FriendsScreen), findsOneWidget);

    routerOf(tester).go('/welcome');
    await tester.pumpAndSettle();
    expect(find.byType(GroupsScreen), findsOneWidget);

    routerOf(tester).go('/welcome/code?from=%2Ffriends');
    await tester.pumpAndSettle();
    expect(find.byType(EmailScreen), findsOneWidget);
    expect(currentUrl(tester), '/welcome/email?from=%2Ffriends');
  });

  /// Every page that this gate can show, with its title and what the server does.
  final pages = [
    ('loading', null, 'Loading your profile'),
    ('loading for long', null, 'Loading your profile'),
    ('offline', SyncProblem.offline, _offline),
    ('delayed', SyncProblem.later, _busy),
    ('sign-in-again', SyncProblem.signInAgain, _signInAgain),
    ('disabled', SyncProblem.accountDisabled, _disabled),
    ('new', null, _setup),
  ];

  /// Opens one of [pages].
  Future<void> openPage(
    WidgetTester tester,
    String page,
    SyncProblem? problem, {
    required Size size,
    Locale locale = const Locale('en'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    server
      ..problem = problem
      ..answer = page.startsWith('loading') ? Completer<void>().future : null;
    await open(
      tester,
      size: size,
      locale: locale,
      textScale: textScale,
      brightness: brightness,
    );
    await waitForWords(tester);
    if (page == 'loading for long') {
      await tester.pump(const Duration(seconds: 5));
    }
  }

  group('every page', () {
    for (final (page, problem, title) in pages) {
      for (final size in const [
        Size(320, 640),
        Size(640, 360),
        Size(1200, 700),
      ]) {
        testWidgets(
          '$page fits ${size.width} x ${size.height} in German with 200% text',
          (tester) async {
            // An overflow fails the test by itself.
            await openPage(
              tester,
              page,
              problem,
              size: size,
              locale: const Locale('de'),
              textScale: 2,
            );
            expect(find.text(title), findsNothing);

            // Everything can be reached.
            final buttons = find.bySubtype<ButtonStyleButton>();
            if (page != 'loading') expect(buttons, findsWidgets);
            for (var i = 0; i < buttons.evaluate().length; i++) {
              await tester.ensureVisible(buttons.at(i));
              await tester.pump(const Duration(seconds: 1));
              expect(buttons.at(i).hitTestable(), findsOneWidget);
            }
            await tester.pumpWidget(const SizedBox());
          },
        );
      }

      for (final brightness in Brightness.values) {
        for (final width in [390.0, 1440.0]) {
          testWidgets('$page is accessible at $width px, ${brightness.name}', (
            tester,
          ) async {
            final handle = tester.ensureSemantics();
            await openPage(
              tester,
              page,
              problem,
              size: Size(width, 844),
              brightness: brightness,
            );
            await expectAccessible(tester);
            if (!page.startsWith('loading')) {
              expect(pageTitle(title), findsOne);
            }
            await tester.pumpWidget(const SizedBox());
            handle.dispose();
          });
        }
      }
    }

    testWidgets('works with the keyboard', (tester) async {
      server
        ..setUpProfile('fake-user')
        ..problem = SyncProblem.offline;
      await open(tester);
      await waitForWords(tester);

      server.problem = null;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(FriendsScreen), findsOneWidget);
    });
  });
}

/// A device with one database, which is already filled.
class _OneDatabase extends MemoryDatabases {
  _OneDatabase(this._database);

  final AppDatabase _database;

  @override
  AppDatabase open(String userId) => _database;
}
