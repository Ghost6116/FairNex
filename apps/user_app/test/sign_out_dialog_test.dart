import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/presentation/profile_setup_screen.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';
import 'package:user_app/features/auth/presentation/welcome_screen.dart';

import 'support/accessibility.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/open_app.dart';
import 'support/sync_device.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 960);

const _isDeleted =
    'The data on this device will be deleted. It stays in your account.';
const _othersKeep =
    'Your other devices then show the sign-in page, at the latest about an '
    'hour after they are online. What is stored there is not deleted. A device '
    'that already asks you to sign in again keeps showing your data.';
const _isLost =
    'If you sign out now, this is lost. Everything else stays in your account.';
const _isUncounted =
    'FairNex cannot tell whether all your changes are in your account yet. If '
    'you sign out now, changes that are missing there are lost.';
const _failed =
    'That did not work. Allow FairNex to save data on this device, then try '
    'again.';

void main() {
  late FakeSyncServer server;
  late FakeAuthRepository auth;

  setUp(() {
    server = FakeSyncServer()..setUpProfile('fake-user');
    auth = FakeAuthRepository(const SignedIn('fake-user', canSync: true));
  });

  Future<void> open(
    WidgetTester tester, {
    String url = '/account',
    Size size = _phone,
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

  final dialog = find.byType(AlertDialog);
  Finder inDialog(Finder matching) =>
      find.descendant(of: dialog, matching: matching);
  final buttons = inDialog(find.bySubtype<ButtonStyleButton>());
  Finder button(String label) =>
      find.ancestor(of: find.text(label), matching: buttons);

  /// Taps on a row of the Account page. Does not wait: a ring may turn.
  Future<void> tapRow(WidgetTester tester, String label) async {
    final row = find.text(label);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
  }

  Future<void> askToSignOut(
    WidgetTester tester, {
    String row = 'Sign out',
  }) async {
    await tapRow(tester, row);
    await tester.pumpAndSettle();
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Navigator).first));

  /// Changes the profile, whatever the server does with it.
  Future<void> change(WidgetTester tester) async {
    await containerOf(tester)
        .read(profileRepositoryProvider)!
        .save(defaultCurrency: 'CHF');
    await tester.pumpAndSettle();
  }

  /// From now on, nobody can read what waits.
  Future<void> closeDatabase(WidgetTester tester) =>
      containerOf(tester).read(currentDatabaseProvider)!.close();

  group('when the server has everything', () {
    testWidgets('it asks, and "Cancel" changes nothing', (tester) async {
      await open(tester);
      await askToSignOut(tester);

      expect(inDialog(find.text('Sign out?')), findsOneWidget);
      expect(find.text(_isDeleted), findsOneWidget);
      expect(find.text(_othersKeep), findsNothing);
      await tester.tap(button('Cancel'));
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(auth.calls, isEmpty);
      expect(currentUrl(tester), '/account');
      // The next time it asks again.
      await askToSignOut(tester);
      expect(find.text(_isDeleted), findsOneWidget);
    });

    testWidgets('a tap next to it, "Back" and Escape are a "Cancel"', (
      tester,
    ) async {
      await open(tester);
      for (final close in <Future<void> Function()>[
        () => tester.tapAt(const Offset(5, 5)),
        tester.binding.handlePopRoute,
        () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
      ]) {
        await askToSignOut(tester);
        expect(dialog, findsOneWidget);
        await close();
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(auth.calls, isEmpty);
        expect(currentUrl(tester), '/account');
      }
    });

    testWidgets('"Sign out" leads to the welcome page', (tester) async {
      await open(tester);
      await askToSignOut(tester);
      await tester.tap(button('Sign out'));
      await tester.pumpAndSettle();

      expect(auth.calls, ['signOut']);
      expect(dialog, findsNothing);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(currentUrl(tester), '/welcome');
    });

    testWidgets('"on all devices" says what stays there', (tester) async {
      await open(tester);
      await askToSignOut(tester, row: 'Sign out on all devices');
      expect(inDialog(find.text('Sign out on all devices?')), findsOneWidget);
      expect(find.text(_isDeleted), findsOneWidget);
      expect(find.text(_othersKeep), findsOneWidget);

      await tester.tap(button('Sign out'));
      await tester.pumpAndSettle();
      expect(auth.calls, ['signOut everywhere']);
      expect(currentUrl(tester), '/welcome');
      expect(find.text('Your other devices are still signed in'), findsNothing);
    });

    testWidgets('it says so when the other devices stay signed in', (
      tester,
    ) async {
      await open(tester);
      await askToSignOut(tester, row: 'Sign out on all devices');
      auth.failure = const SignInFailure(SignInProblem.offline);
      await tester.tap(button('Sign out'));
      await tester.pumpAndSettle();

      expect(currentUrl(tester), '/welcome');
      expect(
        find.text('Your other devices are still signed in'),
        findsOneWidget,
      );
    });
  });

  group('while it works', () {
    /// Tries everything that closes a dialog.
    Future<void> expectStays(WidgetTester tester) async {
      await tester.tapAt(const Offset(5, 5));
      await tester.binding.handlePopRoute();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(seconds: 1));
      expect(dialog, findsOneWidget);
      expect(inDialog(find.byType(CircularProgressIndicator)), findsOneWidget);
      expect(buttons, findsNothing);
      expect(currentUrl(tester), '/account');
    }

    testWidgets('it sends the last changes first and stays open', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      final answer = Completer<void>();
      server.answer = answer.future;
      await tapRow(tester, 'Default currency');
      await tester.pumpAndSettle();
      await tester.tap(find.text('ALL · Albanian Lek'));
      await tester.pumpAndSettle();

      await tapRow(tester, 'Sign out');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.getSemantics(find.text('Sending your last changes')),
        isSemantics(label: 'Sending your last changes', isLiveRegion: true),
      );
      await expectStays(tester);

      answer.complete();
      await tester.pumpAndSettle();
      expect(savedProfile(server, 'fake-user'), ('Mara', 'ALL', null));
      expect(find.text(_isDeleted), findsOneWidget);
      handle.dispose();
    });

    testWidgets('it asks after ten seconds, also when the server never '
        'answers', (tester) async {
      await open(tester);
      server.answer = Completer<void>().future;
      await change(tester);
      await tapRow(tester, 'Sign out');
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('Sending your last changes'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.textContaining(_isLost), findsOneWidget);
    });

    testWidgets('it cannot be closed before this device is signed out', (
      tester,
    ) async {
      await open(tester);
      await askToSignOut(tester);
      final answer = Completer<void>();
      auth.answer = answer.future;
      await tester.tap(button('Sign out'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Signing out'), findsOneWidget);
      await expectStays(tester);

      answer.complete();
      await tester.pumpAndSettle();
      expect(auth.calls, ['signOut']);
      expect(currentUrl(tester), '/welcome');
    });

    testWidgets('two quick taps do nothing twice', (tester) async {
      await open(tester);
      await tapRow(tester, 'Sign out');
      await tester.tap(find.text('Sign out'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);

      final place = tester.getCenter(button('Sign out'));
      await tester.tapAt(place);
      await tester.pump();
      await tester.tapAt(place);
      await tester.pumpAndSettle();
      expect(auth.calls, ['signOut']);
      expect(dialog, findsNothing);
      expect(currentUrl(tester), '/welcome');
    });
  });

  group('when the server does not have everything', () {
    for (final (name, setProblem, words) in [
      (
        'offline',
        (FakeSyncServer server) => server.problem = SyncProblem.offline,
        '1\u00a0change is not in your account yet. $_isLost',
      ),
      (
        'refused',
        (FakeSyncServer server) => server.refusesChanges = true,
        'The server did not accept 1\u00a0change. $_isLost',
      ),
    ]) {
      testWidgets('it says what is lost, and staying is the main button: '
          '$name', (tester) async {
        await open(tester);
        setProblem(server);
        await change(tester);
        await askToSignOut(tester);

        expect(find.text(words), findsOneWidget);
        expect(find.text(_isDeleted), findsNothing);
        final colors = AppColors.of(tester.element(dialog));
        Color? background(String label) => tester
            .widget<Material>(
              find.descendant(
                of: button(label),
                matching: find.byType(Material),
              ),
            )
            .color;
        expect(background('Stay signed in'), colors.primary);
        expect(background('Sign out anyway'), colors.negative);

        await tester.tap(button('Stay signed in'));
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(auth.calls, isEmpty);
        expect(find.text('CHF'), findsOneWidget);

        await askToSignOut(tester);
        await tester.tap(button('Sign out anyway'));
        await tester.pumpAndSettle();
        expect(auth.calls, ['signOut']);
        expect(currentUrl(tester), '/welcome');
        expect(savedProfile(server, 'fake-user'), ('Mara', 'EUR', null));
      });
    }

    testWidgets('it says when nobody knows what is lost, and lets the person '
        'leave all the same', (tester) async {
      await open(tester);
      await closeDatabase(tester);
      await askToSignOut(tester);

      expect(find.text(_isUncounted), findsOneWidget);
      expect(find.text(_isDeleted), findsNothing);
      await tester.tap(button('Stay signed in'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(auth.calls, isEmpty);

      await askToSignOut(tester);
      await tester.tap(button('Sign out anyway'));
      await tester.pumpAndSettle();
      expect(auth.calls, ['signOut']);
      expect(currentUrl(tester), '/welcome');
    });

    testWidgets('the main button is the upper one when there is no room for '
        'both', (tester) async {
      await open(tester, size: const Size(320, 640));
      server.problem = SyncProblem.offline;
      await change(tester);
      await askToSignOut(tester);

      expect(
        tester.getBottomLeft(button('Stay signed in')).dy,
        lessThan(tester.getTopLeft(button('Sign out anyway')).dy),
      );
    });

    testWidgets('it changes its words when the change arrives after all', (
      tester,
    ) async {
      await open(tester);
      server.problem = SyncProblem.offline;
      await change(tester);
      await askToSignOut(tester);
      expect(button('Sign out anyway'), findsOneWidget);

      server.problem = null;
      await tester.pump(const Duration(minutes: 1, seconds: 15));
      await tester.pumpAndSettle();

      expect(find.text(_isDeleted), findsOneWidget);
      expect(button('Sign out anyway'), findsNothing);
    });
  });

  testWidgets('when the device does not let it, it says so and can try again', (
    tester,
  ) async {
    await open(tester);
    await askToSignOut(tester);
    auth.failure = const SignInFailure(SignInProblem.unknown);
    await tester.tap(button('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text(_failed), findsOneWidget);
    expect(currentUrl(tester), '/account');

    auth.failure = null;
    await tester.tap(button('Try again'));
    await tester.pumpAndSettle();
    expect(find.text(_isDeleted), findsOneWidget);
    await tester.tap(button('Sign out'));
    await tester.pumpAndSettle();
    expect(currentUrl(tester), '/welcome');
  });

  testWidgets('it goes away when the person is signed out elsewhere', (
    tester,
  ) async {
    await open(tester);
    await askToSignOut(tester);

    auth.current = const SignedOut(endedByServer: true);
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect(currentUrl(tester), startsWith('/welcome'));
    expect(auth.calls, isEmpty);
  });

  for (final size in [_phone, _desktop]) {
    testWidgets('somebody new can sign out of the profile form, '
        '${size.width} px', (tester) async {
      server = FakeSyncServer();
      await open(tester, url: '/friends', size: size);
      expect(find.byType(ProfileSetupScreen), findsOneWidget);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.text(_isDeleted), findsOneWidget);
      await tester.tap(button('Sign out'));
      await tester.pumpAndSettle();
      expect(currentUrl(tester), '/welcome');
    });
  }

  testWidgets('screen readers call it by its question', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    await askToSignOut(tester);

    expect(
      find.semantics.byPredicate(
        (node) => node.label == 'Sign out?' && node.flagsCollection.namesRoute,
      ),
      findsOne,
    );
    expect(find.semantics.byLabel('Alert'), findsNothing);
    expect(
      tester.getSemantics(inDialog(find.text('Sign out?'))),
      isSemantics(label: 'Sign out?', isHeader: true),
    );
    handle.dispose();
  });

  testWidgets('works with the keyboard', (tester) async {
    await open(tester, size: _desktop);
    await askToSignOut(tester);
    // "Cancel" and then "Sign out".
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(auth.calls, ['signOut']);
  });

  /// Every state, with what leads there and whether a ring turns.
  final states = <(String, Future<void> Function(WidgetTester), bool)>[
    (
      'sending',
      (tester) async {
        server.answer = Completer<void>().future;
        await change(tester);
      },
      true,
    ),
    ('nothing left', (tester) async {}, false),
    (
      'changes left',
      (tester) async {
        server.problem = SyncProblem.offline;
        await change(tester);
      },
      false,
    ),
    ('uncounted', closeDatabase, false),
  ];

  /// Lets the wait for the server run out.
  Future<void> stopWaiting(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }

  Future<void> openState(
    WidgetTester tester,
    Future<void> Function(WidgetTester) lead,
    String row,
  ) async {
    await lead(tester);
    await tapRow(tester, row);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  for (final (name, lead, isBusy) in states) {
    for (final size in const [
      Size(320, 640),
      // With a keyboard, or two apps next to each other.
      Size(320, 256),
      Size(640, 360),
      Size(1200, 700),
    ]) {
      testWidgets(
        '$name fits ${size.width} x ${size.height} in German with 200% text',
        (tester) async {
          // An overflow fails the test by itself.
          await open(
            tester,
            size: size,
            locale: const Locale('de'),
            textScale: 2,
          );
          await openState(tester, lead, 'Auf allen Geräten abmelden');
          expect(
            inDialog(find.byType(CircularProgressIndicator)).evaluate(),
            hasLength(isBusy ? 1 : 0),
          );

          // Nobody can press a button before they have seen the end of the words.
          for (final button in buttons.evaluate()) {
            expect(
              tester.getTopLeft(find.byWidget(button.widget)).dy,
              greaterThan(
                tester
                    .getBottomLeft(
                      find.textContaining('Was dort gespeichert ist'),
                    )
                    .dy,
              ),
            );
          }
          for (final button in buttons.evaluate()) {
            await tester.ensureVisible(find.byWidget(button.widget));
            await tester.pump(const Duration(seconds: 1));
            expect(find.byWidget(button.widget).hitTestable(), findsOneWidget);
          }
          await stopWaiting(tester);
        },
      );
    }

    for (final brightness in Brightness.values) {
      for (final size in [_phone, _desktop]) {
        testWidgets(
          '$name is accessible at ${size.width} px, ${brightness.name}',
          (tester) async {
            final handle = tester.ensureSemantics();
            await open(tester, size: size, brightness: brightness);
            await openState(tester, lead, 'Sign out on all devices');
            await expectAccessible(tester);
            // The name of the dialog, and its title.
            expect(
              find.semantics.byLabel('Sign out on all devices?'),
              findsExactly(2),
            );
            await stopWaiting(tester);
            handle.dispose();
          },
        );
      }
    }
  }
}
