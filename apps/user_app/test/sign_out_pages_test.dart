import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/start/start_problem_app.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';
import 'package:user_app/features/auth/domain/sign_out.dart';
import 'package:user_app/features/auth/presentation/example_card.dart';

import 'support/accessibility.dart';
import 'support/fake_auth_repository.dart';
import 'support/open_app.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 960);

const _tabs = 'Close the other FairNex tabs';
const _data = 'Your data is still on this device';
const _others = 'Your other devices are still signed in';

void main() {
  late FakeAuthRepository auth;

  setUp(
    () => auth = FakeAuthRepository(const SignedIn('fake-user', canSync: true)),
  );

  /// Signs out on all devices, the way the dialog does it.
  Future<void> signOut(WidgetTester tester) async {
    final signOut = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
    ).read(signOutProvider.notifier);
    unawaited(signOut.prepare());
    await tester.pumpAndSettle();
    unawaited(signOut.signOut(everywhere: true));
    await tester.pumpAndSettle();
  }

  group('the welcome page after a sign-out', () {
    for (final size in [_phone, _desktop]) {
      testWidgets(
        'says that data is left, until it is gone, ${size.width} px',
        (tester) async {
          final handle = tester.ensureSemantics();
          await openApp(tester, auth: auth, size: size);

          // The real one says it at the end of the sign-out too.
          auth.leftover = LeftoverData.inUse;
          await auth.signOut();
          await tester.pumpAndSettle();
          expect(currentUrl(tester), '/welcome');
          expect(
            tester.getSemantics(find.text(_tabs)),
            isSemantics(
              label:
                  '$_tabs\nAs soon as they are closed, your data is deleted '
                  'from this browser.',
              isLiveRegion: true,
            ),
          );

          auth.leftover = LeftoverData.notDeleted;
          await tester.pumpAndSettle();
          expect(find.text(_tabs), findsNothing);
          expect(find.text(_data), findsOneWidget);

          auth.leftover = LeftoverData.none;
          await tester.pumpAndSettle();
          expect(find.text(_data), findsNothing);
          expect(
            find.byType(ExampleCard),
            size == _phone ? findsOneWidget : findsWidgets,
          );
          handle.dispose();
        },
      );

      testWidgets('says that the others are still signed in, until the next '
          'sign-in, ${size.width} px', (tester) async {
        await openApp(tester, auth: auth, size: size);
        auth.failure = const SignInFailure(SignInProblem.offline);
        await signOut(tester);
        expect(find.text(_others), findsOneWidget);

        auth
          ..failure = null
          ..current = const SignedIn('fake-user', canSync: true);
        await tester.pumpAndSettle();
        await auth.signOut();
        await tester.pumpAndSettle();
        expect(currentUrl(tester), '/welcome');
        expect(find.text(_others), findsNothing);
      });
    }

    testWidgets('says nothing when everything worked', (tester) async {
      await openApp(tester, auth: auth);
      await signOut(tester);

      expect(currentUrl(tester), '/welcome');
      for (final notice in [_tabs, _data, _others]) {
        expect(find.text(notice), findsNothing);
      }
    });

    testWidgets('can say several things at once', (tester) async {
      auth
        ..current = const SignedOut(endedByServer: true)
        ..leftover = LeftoverData.notDeleted;
      await openApp(tester, auth: auth);

      expect(find.text('You have been signed out'), findsOneWidget);
      expect(find.text(_data), findsOneWidget);
    });

    testWidgets('says nothing to somebody who only signs in again', (
      tester,
    ) async {
      // The data of the last person.
      auth
        ..current = const SignedIn('fake-user', canSync: false)
        ..leftover = LeftoverData.inUse;
      await openApp(tester, auth: auth, size: _desktop, url: '/welcome/email');

      expect(currentUrl(tester), '/welcome/email');
      expect(find.text(_tabs), findsNothing);
    });
  });

  /// Opens the page "FairNex cannot start" for somebody who is signed in.
  Future<void> openProblem(
    WidgetTester tester, {
    required Size size,
    Locale locale = const Locale('en'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher
      ..textScaleFactorTestValue = textScale
      ..platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
        child: StartProblemApp(locale: locale, canSignOut: true),
      ),
    );
  }

  group('the page "FairNex cannot start"', () {
    testWidgets('signs out once, also with the keyboard', (tester) async {
      await openProblem(tester, size: _phone);
      final answer = Completer<void>();
      auth.answer = answer.future;

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.tap(find.text('Sign out'));
      expect(auth.calls, ['signOut']);

      answer.complete();
      await tester.pumpAndSettle();
      expect(auth.current, const SignedOut());
    });
  });

  for (final size in const [Size(320, 640), Size(640, 360), Size(1200, 700)]) {
    testWidgets(
      'fits ${size.width} x ${size.height} in German with 200% text',
      (tester) async {
        // An overflow fails the test by itself.
        const german = Locale('de');
        await openProblem(tester, size: size, locale: german, textScale: 2);
        auth.failure = const SignInFailure(SignInProblem.unknown);
        await tester.ensureVisible(find.text('Abmelden'));
        await tester.tap(find.text('Abmelden'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Das hat nicht geklappt'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());

        for (final leftover in LeftoverData.values) {
          await openApp(
            tester,
            auth: FakeAuthRepository(const SignedOut(endedByServer: true))
              ..leftover = leftover,
            size: size,
            locale: german,
            textScale: 2,
          );
          await tester.pumpWidget(const SizedBox());
        }

        await openApp(
          tester,
          auth: auth,
          size: size,
          locale: german,
          textScale: 2,
        );
        auth.failure = const SignInFailure(SignInProblem.offline);
        await signOut(tester);
        expect(find.textContaining('Deine anderen Geräte'), findsOneWidget);
      },
    );
  }

  for (final brightness in Brightness.values) {
    for (final size in [_phone, _desktop]) {
      testWidgets('is accessible at ${size.width} px, ${brightness.name}', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await openProblem(tester, size: size, brightness: brightness);
        await expectAccessible(tester);
        expect(pageTitle('FairNex cannot start'), findsOne);
        auth.failure = const SignInFailure(SignInProblem.unknown);
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        await expectAccessible(tester);
        await tester.pumpWidget(const SizedBox());

        await openApp(tester, auth: auth, size: size, brightness: brightness);
        auth.failure = const SignInFailure(SignInProblem.offline);
        await signOut(tester);
        for (final leftover in LeftoverData.values) {
          auth.leftover = leftover;
          await tester.pumpAndSettle();
          await expectAccessible(tester);
        }
        handle.dispose();
      });
    }
  }
}
