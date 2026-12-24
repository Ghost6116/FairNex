import 'dart:async';
import 'dart:io';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/not_found_screen.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/sign_in_code.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';
import 'package:user_app/features/auth/presentation/code_screen.dart';
import 'package:user_app/features/auth/presentation/email_screen.dart';
import 'package:user_app/features/auth/presentation/sign_in_problem_text.dart';
import 'package:user_app/features/auth/presentation/welcome_screen.dart';
import 'package:user_app/features/friends/presentation/friends_screen.dart';
import 'package:user_app/features/groups/presentation/groups_screen.dart';

import 'support/fake_auth_repository.dart';
import 'support/fake_browser.dart';
import 'support/open_app.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 960);
const _mara = 'mara@example.com';
const _ben = 'ben@example.com';
const _signedIn = SignedIn('fake-user', canSync: true);

/// A valid address that is too long for one line and has no place to break.
final _longAddress =
    '${'very.long.address.' * 6}mara@${'mail.' * 20}example.com';

void main() {
  late FakeAuthRepository auth;

  setUp(() => auth = FakeAuthRepository());

  final field = find.byType(TextField);
  final mainButton = find.byType(FilledButton);
  final shown = find.byType(EditableText);
  String typed(WidgetTester tester) =>
      tester.widget<EditableText>(shown).controller.text;
  bool isBusy() => find.byType(CircularProgressIndicator).evaluate().isNotEmpty;

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> pressEnter(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
  }

  /// Opens the page for the email address.
  Future<void> openEmail(
    WidgetTester tester, {
    String url = '/',
    Size size = _phone,
    Locale locale = const Locale('en'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    await openApp(
      tester,
      auth: auth,
      url: url,
      size: size,
      locale: locale,
      textScale: textScale,
      brightness: brightness,
    );
    // Wide windows have the field on the first page.
    if (field.evaluate().isEmpty) await tap(tester, mainButton);
    expect(find.byType(EmailScreen), findsOneWidget);
  }

  /// Opens the page for the code. It went to [email].
  Future<void> openCode(
    WidgetTester tester, {
    String email = _mara,
    String url = '/',
    Size size = _phone,
    Locale locale = const Locale('en'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    await openEmail(
      tester,
      url: url,
      size: size,
      locale: locale,
      textScale: textScale,
      brightness: brightness,
    );
    await tester.enterText(field, email);
    await pressEnter(tester);
    expect(find.byType(CodeScreen), findsOneWidget);
  }

  testWidgets('on a phone, the keyboard stays open until the sign-in is done', (
    tester,
  ) async {
    Future<void> enter(String text, TextInputAction key) async {
      await tester.enterText(field, text);
      await tester.testTextInput.receiveAction(key);
      await tester.pump();
    }

    await openEmail(tester);
    tester.testTextInput.log.clear();
    // Refused by the app, refused by the server after a while, incomplete, wrong.
    await enter('mara', TextInputAction.send);
    expect(find.textContaining('does not look like'), findsOneWidget);
    final answer = Completer<void>();
    auth
      ..answer = answer.future
      ..failure = const SignInFailure(SignInProblem.offline);
    await enter(_mara, TextInputAction.send);
    expect(isBusy(), isTrue);
    answer.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection'), findsOneWidget);
    auth
      ..answer = null
      ..failure = null;
    await enter(_mara, TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.byType(CodeScreen), findsOneWidget);
    await enter('1234', TextInputAction.done);
    expect(find.textContaining('still missing'), findsOneWidget);
    auth.failure = const SignInFailure(SignInProblem.wrongOrExpiredCode);
    await tester.enterText(field, '11111111');
    await tester.pumpAndSettle();
    expect(find.textContaining('wrong or too old'), findsOneWidget);

    expect(
      tester.testTextInput.log.map((call) => call.method),
      isNot(contains('TextInput.hide')),
    );
    expect(tester.testTextInput.isVisible, isTrue);
  });

  group('the way through the sign-in', () {
    testWidgets('on a phone', (tester) async {
      await openApp(tester, auth: auth);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(FairNexLogo), findsOneWidget);
      expect(find.text('Split bills. Stay friends.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(currentUrl(tester), '/welcome');

      await tap(tester, find.text('Continue with email'));
      expect(find.text('What is your email address?'), findsOneWidget);
      expect(currentUrl(tester), '/welcome/email');
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.enterText(field, _mara);
      await tap(tester, find.text('Email me a code'));
      expect(auth.calls, ['requestCode $_mara']);
      expect(find.text('Check your email'), findsOneWidget);
      expect(find.text(_mara), findsOneWidget);
      expect(currentUrl(tester), '/welcome/code');
      expect(tester.testTextInput.isVisible, isTrue);

      // The last digit sends the code.
      await tester.enterText(field, '1234567');
      await tester.pumpAndSettle();
      expect(auth.calls, hasLength(1));
      await tester.enterText(field, '12345678');
      await tester.pumpAndSettle();

      expect(auth.calls.last, 'confirmCode $_mara 12345678');
      expect(auth.calls, hasLength(2));
      expect(find.byType(GroupsScreen), findsOneWidget);
      expect(find.byType(WelcomeScreen, skipOffstage: false), findsNothing);
      expect(currentUrl(tester), '/groups');
    });

    testWidgets('in a wide window, next to the panel', (tester) async {
      await openApp(tester, auth: auth, size: _desktop);
      expect(find.text('Welcome to FairNex'), findsOneWidget);
      expect(find.text('Split bills.\nStay friends.'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.enterText(field, _mara);
      await pressEnter(tester);
      expect(find.text('Check your email'), findsOneWidget);
      expect(find.text('Split bills.\nStay friends.'), findsOneWidget);
      expect(currentUrl(tester), '/welcome/code');

      await tap(tester, find.text('Use another address'));
      expect(find.text('Welcome to FairNex'), findsOneWidget);
      expect(typed(tester), _mara);

      await tester.enterText(field, _ben);
      await pressEnter(tester);
      await tester.enterText(field, '12345678');
      await tester.pumpAndSettle();
      expect(auth.calls.last, 'confirmCode $_ben 12345678');
      expect(find.byType(GroupsScreen), findsOneWidget);
    });

    testWidgets('only with the keyboard', (tester) async {
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      /// Presses Tab until [button] has the focus, and then Enter.
      Future<void> choose(Finder button) async {
        bool hasFocus() {
          final focus = FocusManager.instance.primaryFocus?.context;
          final focused = find.byElementPredicate((e) => e == focus);
          return find
              .descendant(of: button, matching: focused)
              .evaluate()
              .isNotEmpty;
        }

        for (var i = 0; i < 10 && !hasFocus(); i++) {
          await press(LogicalKeyboardKey.tab);
        }
        expect(hasFocus(), isTrue, reason: '$button is out of reach');
        await press(LogicalKeyboardKey.enter);
      }

      await openApp(tester, auth: auth);
      await choose(find.widgetWithText(TextButton, 'Deutsch'));
      expect(find.text('Weiter mit E-Mail'), findsOneWidget);
      await choose(find.widgetWithText(TextButton, 'English'));

      await choose(mainButton);
      tester.testTextInput.enterText(_mara);
      await choose(mainButton);
      expect(find.byType(CodeScreen), findsOneWidget);

      await choose(find.widgetWithText(TextButton, 'Use another address'));
      expect(find.byType(EmailScreen), findsOneWidget);
      await choose(mainButton);

      auth.failure = const SignInFailure(SignInProblem.offline);
      tester.testTextInput.enterText('12345678');
      await tester.pumpAndSettle();
      auth.failure = null;
      await choose(mainButton);

      expect(find.byType(GroupsScreen), findsOneWidget);
    });

    testWidgets('no page but the right one is ever drawn', (tester) async {
      for (final (account, url, expected) in [
        (const SignedOut(), '/groups', WelcomeScreen),
        (const SignedOut(), '/welcome/code', EmailScreen),
        (_signedIn, '/welcome', GroupsScreen),
        (_signedIn, '/welcome/code?from=%2Ffriends', FriendsScreen),
      ]) {
        final drawn = <Type>{};
        var isWatching = true;
        void look(Duration _) {
          if (!isWatching) return;
          for (final page in [
            WelcomeScreen,
            EmailScreen,
            CodeScreen,
            GroupsScreen,
            FriendsScreen,
            NotFoundScreen,
          ]) {
            if (find.byType(page).evaluate().isNotEmpty) drawn.add(page);
          }
          tester.binding.addPostFrameCallback(look);
        }

        tester.binding.addPostFrameCallback(look);
        await openApp(tester, auth: FakeAuthRepository(account), url: url);
        isWatching = false;
        expect(drawn, {expected}, reason: url);
        // The next round starts the app again.
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('the email address', () {
    for (final wrong in [
      '',
      '   ',
      'mara',
      'mara@',
      'mara@example',
      '@example.com',
      'mara@@example.com',
      'mara maier@example.com',
    ]) {
      testWidgets('"$wrong" does not reach the server', (tester) async {
        await openEmail(tester);
        await tester.enterText(field, wrong);
        await pressEnter(tester);

        expect(auth.calls, isEmpty);
        expect(find.textContaining('does not look like'), findsOneWidget);
        // The person can correct it at once.
        expect(tester.testTextInput.isVisible, isTrue);

        await tester.enterText(field, 'mara@x');
        await tester.pump();
        expect(find.textContaining('does not look like'), findsNothing);
      });
    }

    testWidgets('may have a space at its end, as phones like to add one', (
      tester,
    ) async {
      await openCode(tester, email: ' $_mara ');

      expect(auth.calls, ['requestCode $_mara']);
      expect(find.text(_mara), findsOneWidget);
    });

    testWidgets('gets the right keyboard and offers from the device', (
      tester,
    ) async {
      await openEmail(tester);

      final input = tester.widget<TextField>(field);
      expect(input.keyboardType, TextInputType.emailAddress);
      expect(input.autofillHints, [AutofillHints.email]);
      expect(input.autocorrect, isFalse);
    });

    testWidgets('is asked for only once while the server is slow', (
      tester,
    ) async {
      final answer = Completer<void>();
      auth.answer = answer.future;
      await openEmail(tester);
      await tester.enterText(field, _mara);
      await tester.tap(mainButton);
      await tester.pump();
      expect(isBusy(), isTrue);

      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.tap(mainButton, warnIfMissed: false);
      await tester.pump();
      expect(auth.calls, hasLength(1));

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CodeScreen), findsOneWidget);
    });

    // The page slides out for about half a second. An endless loop there once froze the app.
    for (final late in [0, 100, 400, 1000]) {
      for (final failure in [null, SignInProblem.offline]) {
        testWidgets('an answer $late ms after "Back" opens nothing, '
            '${failure?.name ?? 'sent'}', (tester) async {
          final answer = Completer<void>();
          auth.answer = answer.future;
          if (failure != null) auth.failure = SignInFailure(failure);
          await openEmail(tester);
          await tester.enterText(field, _mara);
          await tester.tap(mainButton);
          await tester.pump();

          await tester.tap(find.byType(BackButton));
          await tester.pump();
          await tester.pump(Duration(milliseconds: late));
          answer.complete();
          await tester.pumpAndSettle();

          expect(find.byType(WelcomeScreen), findsOneWidget);
          expect(find.byType(EmailScreen), findsNothing);
          expect(currentUrl(tester), '/welcome');
          expect(tester.testTextInput.isVisible, isFalse);
        });
      }
    }

    testWidgets('a late answer for an old one changes nothing', (tester) async {
      final answer = Completer<void>();
      auth.answer = answer.future;
      await openEmail(tester);
      await tester.enterText(field, _mara);
      await tester.tap(mainButton);
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      auth.answer = null;
      await tap(tester, mainButton);
      await tester.enterText(field, _ben);
      await pressEnter(tester);
      expect(find.text(_ben), findsOneWidget);

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.text(_ben), findsOneWidget);
      await tester.enterText(field, '12345678');
      await tester.pumpAndSettle();
      expect(auth.calls.last, 'confirmCode $_ben 12345678');
    });

    testWidgets('typed in a wide window survives a narrow one', (tester) async {
      await openApp(tester, auth: auth, size: _desktop);
      await tester.enterText(field, _mara);

      tester.view.physicalSize = const Size(1000, 960);
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      await tap(tester, mainButton);
      expect(typed(tester), _mara);

      await tap(tester, find.byType(BackButton));
      tester.view.physicalSize = _desktop;
      await tester.pumpAndSettle();
      expect(typed(tester), _mara);
    });

    testWidgets('sent just before the window got narrower needs no new code', (
      tester,
    ) async {
      final answer = Completer<void>();
      auth.answer = answer.future;
      await openApp(tester, auth: auth, size: _desktop);
      await tester.enterText(field, _mara);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();

      tester.view.physicalSize = const Size(1000, 960);
      await tester.pump();
      answer.complete();
      await tester.pumpAndSettle();
      expect(currentUrl(tester), '/welcome');

      await tap(tester, mainButton);
      await pressEnter(tester);
      expect(find.byType(CodeScreen), findsOneWidget);
      expect(auth.calls, ['requestCode $_mara']);
    });

    testWidgets('is never saved, logged or in the address bar', (tester) async {
      final browser = FakeBrowser(tester, '/friends');
      final notes = <String, String>{};
      final console = <String?>[];
      final debugPrintBefore = debugPrint;
      debugPrint = (text, {wrapWidth}) => console.add(text);

      await openApp(tester, auth: auth, url: '/friends', preferences: notes);
      await tap(tester, find.text('Deutsch'));
      await tap(tester, mainButton);
      auth.failure = const SignInFailure(SignInProblem.unknown);
      await tester.enterText(field, _mara);
      await pressEnter(tester);
      auth.failure = null;
      await pressEnter(tester);
      auth.failure = const SignInFailure(SignInProblem.wrongOrExpiredCode);
      await tester.enterText(field, '48151623');
      await tester.pumpAndSettle();
      auth.failure = null;
      await tap(tester, mainButton);
      debugPrint = debugPrintBefore;

      expect(find.byType(FriendsScreen), findsOneWidget);
      expect(browser.seen, contains('/welcome/code?from=%2Ffriends'));
      final traces = [...browser.seen, ...console, '$notes'].join('\n');
      expect(traces, isNot(contains('mara')));
      expect(traces, isNot(contains('example')));
      expect(traces, isNot(contains('4815')));
      // The language is the only note.
      expect(notes, {'language': 'de'});
    });
  });

  group('the code', () {
    for (final pasted in [
      '48151623',
      '4815 1623',
      '4815-1623',
      ' 48151623\n',
      'Code: 4815 1623.',
    ]) {
      testWidgets('may be pasted as "${pasted.trim()}"', (tester) async {
        await openCode(tester);
        await tester.enterText(field, pasted);
        await tester.pumpAndSettle();

        expect(auth.calls.last, 'confirmCode $_mara 48151623');
      });
    }

    testWidgets('takes digits only, from the device too', (tester) async {
      await openCode(tester);
      await tester.enterText(field, 'a1b2');
      await tester.pump();
      expect(typed(tester), '12');

      final input = tester.widget<TextField>(field);
      expect(input.keyboardType, TextInputType.number);
      expect(input.autofillHints, [AutofillHints.oneTimeCode]);
      expect(auth.calls, hasLength(1));
    });

    testWidgets('has to be complete', (tester) async {
      await openCode(tester);
      await tester.enterText(field, '1234');
      await tap(tester, mainButton);

      expect(auth.calls, hasLength(1));
      expect(
        find.text('The code has 8 digits. Some are still missing.'),
        findsOneWidget,
      );
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.enterText(field, '12345');
      await tester.pump();
      expect(find.textContaining('still missing'), findsNothing);
    });

    testWidgets('a wrong one is selected, so typing replaces it', (
      tester,
    ) async {
      await openCode(tester);
      auth.failure = const SignInFailure(SignInProblem.wrongOrExpiredCode);
      await tester.enterText(field, '11111111');
      await tester.pumpAndSettle();

      expect(find.textContaining('wrong or too old'), findsOneWidget);
      expect(
        tester.widget<EditableText>(shown).controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 8),
      );
      expect(tester.testTextInput.isVisible, isTrue);

      auth.failure = null;
      await tester.enterText(field, '22222222');
      await tester.pumpAndSettle();
      expect(find.byType(GroupsScreen), findsOneWidget);
    });

    testWidgets('is sent only once while the server is slow', (tester) async {
      await openCode(tester);
      final answer = Completer<void>();
      auth.answer = answer.future;
      await tester.enterText(field, '12345678');
      await tester.pump();
      expect(isBusy(), isTrue);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(auth.calls, hasLength(2));

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.byType(GroupsScreen), findsOneWidget);
    });

    testWidgets('signs nobody in who has gone back while it was checked', (
      tester,
    ) async {
      for (final leave in <Future<void> Function()>[
        () => tester.tap(find.text('Use another address')),
        () => tester.binding.handlePopRoute(),
      ]) {
        auth = FakeAuthRepository();
        await openCode(tester);
        final answer = Completer<void>();
        auth.answer = answer.future;
        await tester.enterText(field, '12345678');
        await tester.pump();
        await leave();
        // The answer comes while the page still slides out.
        await tester.pump();
        expect(find.byType(CodeScreen), findsOneWidget);
        expect(currentUrl(tester), '/welcome/email');

        answer.complete();
        await tester.pumpAndSettle();
        expect(auth.current, const SignedOut());
        expect(currentUrl(tester), '/welcome/email');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('corrected while the first one is checked, is sent too', (
      tester,
    ) async {
      await openCode(tester);
      final first = Completer<void>();
      final second = Completer<void>();
      auth
        ..answer = first.future
        ..failure = const SignInFailure(SignInProblem.wrongOrExpiredCode);
      await tester.enterText(field, '11111111');
      await tester.enterText(field, '11111112');
      await tester.pump();
      expect(auth.calls.last, 'confirmCode $_mara 11111111');

      auth.answer = second.future;
      first.complete();
      await tester.pump();
      expect(auth.calls.last, 'confirmCode $_mara 11111112');
      expect(find.textContaining('wrong or too old'), findsNothing);
      expect(isBusy(), isTrue);

      auth.failure = null;
      second.complete();
      await tester.pumpAndSettle();
      expect(find.byType(GroupsScreen), findsOneWidget);
    });

    testWidgets('half corrected gets no error of the first one', (
      tester,
    ) async {
      await openCode(tester);
      final answer = Completer<void>();
      auth
        ..answer = answer.future
        ..failure = const SignInFailure(SignInProblem.wrongOrExpiredCode);
      await tester.enterText(field, '11111111');
      await tester.enterText(field, '1111111');
      await tester.pump();

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('wrong or too old'), findsNothing);
      expect(typed(tester), '1111111');
      expect(isBusy(), isFalse);
      expect(auth.calls, hasLength(2));
    });

    testWidgets('a long address does not break the page', (tester) async {
      await openCode(tester, email: _longAddress, size: const Size(320, 640));

      final address = tester.renderObject<RenderParagraph>(
        find.text(_longAddress),
      );
      expect(address.didExceedMaxLines, isFalse);
      expect(address.size.width, lessThanOrEqualTo(320 - 2 * 24));
    });

    test('has the length that the server sends', () {
      final config = File('../../supabase/config.jsonc').readAsStringSync();

      expect(config, contains('"otp_length": ${SignInCode.length},'));
      // The texts say so.
      expect(config, contains('"otp_expiry": 600,'));
      for (final language in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(language);
        expect(l10n.codeSentTo, contains('${SignInCode.length}'));
        expect(l10n.signInIncompleteCode, contains('${SignInCode.length}'));
        expect(l10n.codeHelp, contains('10'));
      }
    });
  });

  testWidgets('screen readers say the same error again after every try', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openEmail(tester);

    Future<void> tryTwice(String wrong, String error) async {
      await tester.enterText(field, wrong);
      final nodes = <int>{};
      for (var i = 0; i < 2; i++) {
        await tap(tester, mainButton);
        final node = tester.getSemantics(find.text(error));
        expect(node, isSemantics(label: error, isLiveRegion: true));
        nodes.add(node.id);
      }
      // Only a new live region is read out when its words are the same.
      expect(nodes, hasLength(2), reason: error);
    }

    await tryTwice(
      'mara',
      'This does not look like an email address. Check it for typos.',
    );
    await tester.enterText(field, _mara);
    await pressEnter(tester);
    await tryTwice('1234', 'The code has 8 digits. Some are still missing.');
    handle.dispose();
  });

  group('a new code', () {
    final newCode = find.text('Send a new code');

    testWidgets('can be sent after a minute', (tester) async {
      await openCode(tester);
      expect(find.text('New code in 60\u00a0s'), findsOneWidget);
      await tester.tap(find.text('New code in 60\u00a0s'));
      await tester.pump(const Duration(seconds: 1));
      expect(auth.calls, hasLength(1));
      expect(find.text('New code in 59\u00a0s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 58));
      expect(find.text('New code in 1\u00a0s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(newCode, findsOneWidget);

      await tester.enterText(field, '1234');
      await tap(tester, newCode);
      expect(auth.calls, ['requestCode $_mara', 'requestCode $_mara']);
      expect(find.textContaining('Only the newest one works'), findsOneWidget);
      expect(find.text('New code in 60\u00a0s'), findsOneWidget);
      expect(typed(tester), isEmpty);
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('says what went wrong, next to the button', (tester) async {
      await openCode(tester);
      await tester.pump(const Duration(minutes: 2));
      auth.failure = const SignInFailure(SignInProblem.tooManyRequests);
      await tester.enterText(field, '1234');
      await tap(tester, newCode);

      expect(find.textContaining('Wait a few minutes'), findsOneWidget);
      // The code itself is not the problem.
      expect(
        tester.widget<LabeledField>(find.byType(LabeledField)).errorText,
        isNull,
      );
      expect(typed(tester), '1234');

      auth.failure = null;
      await tap(tester, newCode);
      expect(find.textContaining('Wait a few minutes'), findsNothing);
      expect(find.textContaining('Only the newest one works'), findsOneWidget);
    });

    testWidgets('is asked for only once, and the page says so meanwhile', (
      tester,
    ) async {
      await openCode(tester);
      await tester.pump(const Duration(minutes: 2));
      final answer = Completer<void>();
      auth.answer = answer.future;
      await tester.tap(newCode);
      await tester.tap(newCode);
      await tester.pump();

      expect(auth.calls, hasLength(2));
      expect(find.text('Sending the code'), findsOneWidget);

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.text('Sending the code'), findsNothing);
      expect(find.textContaining('Only the newest one works'), findsOneWidget);
    });

    testWidgets('that comes late does not bring back an old address', (
      tester,
    ) async {
      await openCode(tester);
      await tester.pump(const Duration(minutes: 2));
      final answer = Completer<void>();
      auth.answer = answer.future;
      await tester.tap(newCode);
      await tester.pump();
      await tap(tester, find.text('Use another address'));
      auth.answer = null;
      await tester.enterText(field, _ben);
      await pressEnter(tester);

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.text(_ben), findsOneWidget);
      expect(find.text(_mara), findsNothing);
    });

    testWidgets('is not needed for an address that just got one', (
      tester,
    ) async {
      await openCode(tester);
      await tester.pump(const Duration(seconds: 10));
      for (final address in [_ben, 'Mara@Example.com']) {
        await tap(tester, find.text('Use another address'));
        await tester.enterText(field, address);
        await pressEnter(tester);
        expect(find.byType(CodeScreen), findsOneWidget);
      }

      expect(auth.calls, ['requestCode $_mara', 'requestCode $_ben']);
      expect(find.text(_mara), findsOneWidget);
      // The first address has waited longer than the second.
      final wait = tester
          .widget<Text>(find.textContaining('New code in'))
          .data!;
      final seconds = int.parse(RegExp(r'\d+').firstMatch(wait)![0]!);
      expect(seconds, inInclusiveRange(40, 50));

      await tester.pump(Duration(seconds: seconds));
      await tap(tester, newCode);
      expect(auth.calls.last, 'requestCode $_mara');
    });

    testWidgets('that the server refuses may be there already', (tester) async {
      auth.failure = const SignInFailure(SignInProblem.tooManyRequests);
      await openEmail(tester, url: '/friends');
      await tester.enterText(field, _mara);
      expect(find.text('I already have a code'), findsNothing);
      await pressEnter(tester);

      // Another address is another matter.
      await tester.enterText(field, _ben);
      await tester.pump();
      expect(find.text('I already have a code'), findsNothing);
      await pressEnter(tester);

      auth.failure = null;
      await tap(tester, find.text('I already have a code'));
      expect(currentUrl(tester), '/welcome/code?from=%2Ffriends');
      expect(find.text(_ben), findsOneWidget);
      expect(find.text('New code in 60\u00a0s'), findsOneWidget);
      await tester.enterText(field, '12345678');
      await tester.pumpAndSettle();
      expect(auth.calls, [
        'requestCode $_mara',
        'requestCode $_ben',
        'confirmCode $_ben 12345678',
      ]);
      expect(find.byType(FriendsScreen), findsOneWidget);
    });

    testWidgets('is not needed for the same address on a detour', (
      tester,
    ) async {
      await openCode(tester);
      await tap(tester, find.text('Use another address'));
      expect(typed(tester), _mara);
      await pressEnter(tester);

      expect(find.byType(CodeScreen), findsOneWidget);
      expect(auth.calls, hasLength(1));

      // Another address gets its own code at once.
      await tap(tester, find.text('Use another address'));
      await tester.enterText(field, _ben);
      await pressEnter(tester);
      expect(auth.calls.last, 'requestCode $_ben');
      expect(find.text('New code in 60\u00a0s'), findsOneWidget);
    });
  });

  group('every problem has its own words', () {
    for (final language in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(language);
      final code = language.languageCode;

      test('in $code', () {
        final texts = {
          for (final problem in SignInProblem.values) problem.text(l10n),
        };
        expect(texts, hasLength(SignInProblem.values.length));
      });

      for (final problem in SignInProblem.values) {
        testWidgets('${problem.name} at the address, $code', (tester) async {
          auth.failure = SignInFailure(problem);
          await openEmail(tester, locale: language);
          await tester.enterText(field, _mara);
          await pressEnter(tester);

          expect(find.text(problem.text(l10n)), findsOneWidget);
          expect(find.byType(EmailScreen), findsOneWidget);
          expect(typed(tester), _mara);
          expect(isBusy(), isFalse);

          auth.failure = null;
          await tap(tester, mainButton);
          expect(find.byType(CodeScreen), findsOneWidget);
        });

        testWidgets('${problem.name} at the code, $code', (tester) async {
          await openCode(tester, locale: language);
          auth.failure = SignInFailure(problem);
          await tester.enterText(field, '12345678');
          await tester.pumpAndSettle();

          expect(find.text(problem.text(l10n)), findsOneWidget);
          expect(find.byType(CodeScreen), findsOneWidget);
          expect(isBusy(), isFalse);

          auth.failure = null;
          await tap(tester, mainButton);
          expect(find.byType(GroupsScreen), findsOneWidget);
        });
      }
    }
  });

  group('the route guard', () {
    testWidgets('leads back to the page that somebody wanted', (tester) async {
      await openCode(tester, url: '/friends?x=1');
      expect(currentUrl(tester), '/welcome/code?from=%2Ffriends%3Fx%3D1');

      await tester.enterText(field, '12345678');
      await tester.pumpAndSettle();

      expect(find.byType(FriendsScreen), findsOneWidget);
      expect(currentUrl(tester), '/friends?x=1');
    });

    testWidgets('never leads out of the app', (tester) async {
      await openCode(tester, url: '/welcome?from=%2F%2Fexample.com');
      await tester.enterText(field, '12345678');
      await tester.pumpAndSettle();

      expect(currentUrl(tester), '/groups');
    });

    for (final (size, page) in [
      (_phone, 'What is your email address?'),
      (_desktop, 'Welcome to FairNex'),
    ]) {
      testWidgets(
        'a reload at the code asks for the address again, ${size.width} px',
        (tester) async {
          await openApp(
            tester,
            auth: auth,
            url: '/welcome/code?from=%2Ffriends',
            size: size,
          );

          expect(find.text(page), findsOneWidget);
          expect(currentUrl(tester), '/welcome/email?from=%2Ffriends');
          expect(typed(tester), isEmpty);
        },
      );
    }

    testWidgets('a reload at the address stays there', (tester) async {
      await openApp(tester, auth: auth, url: '/welcome/email?from=%2Ffriends');

      expect(find.byType(EmailScreen), findsOneWidget);
      expect(currentUrl(tester), '/welcome/email?from=%2Ffriends');
    });

    testWidgets('signed in never sees the sign-in', (tester) async {
      auth.current = _signedIn;
      await openApp(tester, auth: auth, url: '/friends');
      expect(find.byType(FriendsScreen), findsOneWidget);

      for (final url in ['/welcome', '/welcome/email', '/welcome/code']) {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(url);
        await tester.pumpAndSettle();
        expect(find.byType(GroupsScreen), findsOneWidget);
        expect(currentUrl(tester), '/groups');
      }
    });

    testWidgets('a lost session changes nothing on the open page', (
      tester,
    ) async {
      auth.current = _signedIn;
      await openApp(tester, auth: auth, url: '/friends?x=1');
      final page = tester.element(find.byType(FriendsScreen));

      auth.current = const SignedIn('fake-user', canSync: false);
      await tester.pumpAndSettle();
      auth.current = _signedIn;
      await tester.pumpAndSettle();

      expect(tester.element(find.byType(FriendsScreen)), same(page));
      expect(currentUrl(tester), '/friends?x=1');
    });

    for (final size in [_phone, _desktop]) {
      testWidgets(
        'a session ended by the server is explained, ${size.width} px',
        (tester) async {
          auth.current = _signedIn;
          await openApp(tester, auth: auth, url: '/friends', size: size);
          expect(find.text('You have been signed out'), findsNothing);

          auth.current = const SignedOut(endedByServer: true);
          await tester.pumpAndSettle();
          expect(currentUrl(tester), '/welcome?from=%2Ffriends');
          expect(find.text('You have been signed out'), findsOneWidget);
          expect(
            find.textContaining('Your data is still on this device'),
            findsOneWidget,
          );

          if (size == _phone) await tap(tester, mainButton);
          await tester.enterText(field, _mara);
          await pressEnter(tester);
          await tester.enterText(field, '12345678');
          await tester.pumpAndSettle();
          expect(find.byType(FriendsScreen), findsOneWidget);
        },
      );
    }

    testWidgets('whoever signs in after a sign-out starts at the groups', (
      tester,
    ) async {
      auth.current = _signedIn;
      await openApp(tester, auth: auth, url: '/account');

      await auth.signOut();
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.text('You have been signed out'), findsNothing);
      expect(currentUrl(tester), '/welcome');
    });

    testWidgets('a damaged link opens its page without the damaged part', (
      tester,
    ) async {
      for (final (account, url, target) in [
        (_signedIn, '/friends?x=%FF', '/friends'),
        (_signedIn, '/welcome?from=%2Ffriends%3Fx%3D%25FF', '/friends'),
        (_signedIn, '/nowhere?x=%FF', '/nowhere'),
        (const SignedOut(), '/welcome?from=%FF', '/welcome'),
        (const SignedOut(), '/friends?x=%FF', '/welcome?from=%2Ffriends'),
      ]) {
        await openApp(tester, auth: FakeAuthRepository(account), url: url);
        expect(currentUrl(tester), target, reason: url);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('an unknown address says so, also signed out', (tester) async {
      await openApp(tester, auth: auth, url: '/nowhere');
      expect(find.byType(NotFoundScreen), findsOneWidget);
      expect(currentUrl(tester), '/nowhere');

      await tap(tester, find.text('Go to Groups'));
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });
  });

  group('back', () {
    testWidgets('on Android goes through the steps and leaves the app', (
      tester,
    ) async {
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call.method);
          return null;
        },
      );
      Future<void> goBack() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      await openCode(tester, url: '/friends');
      await goBack();
      expect(find.byType(EmailScreen), findsOneWidget);
      expect(currentUrl(tester), '/welcome/email?from=%2Ffriends');
      await goBack();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(currentUrl(tester), '/welcome?from=%2Ffriends');
      expect(calls, isNot(contains('SystemNavigator.pop')));
      await goBack();
      expect(calls, contains('SystemNavigator.pop'));
    });

    testWidgets('the arrow goes one step back', (tester) async {
      await openCode(tester);

      await tap(tester, find.byType(BackButton));
      expect(find.byType(EmailScreen), findsOneWidget);
      await tap(tester, find.byType(BackButton));
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    testWidgets('in a browser goes through the steps', (tester) async {
      final browser = FakeBrowser(tester, '/friends');
      await openCode(tester, url: '/friends');
      expect(browser.history, [
        '/welcome?from=%2Ffriends',
        '/welcome/email?from=%2Ffriends',
        '/welcome/code?from=%2Ffriends',
      ]);

      await browser.back();
      expect(find.byType(EmailScreen), findsOneWidget);
      await browser.back();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      await browser.back();
      expect(browser.hasLeft, isTrue);
    });

    testWidgets('in a browser stops the check of a code', (tester) async {
      final browser = FakeBrowser(tester, '/');
      await openCode(tester);
      final answer = Completer<void>();
      auth.answer = answer.future;
      await tester.enterText(field, '12345678');
      await tester.pump();

      // The ring turns until the answer comes, so the page is not still before that.
      unawaited(Future.delayed(const Duration(seconds: 2), answer.complete));
      await browser.back();
      expect(find.byType(EmailScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(answer.isCompleted, isTrue);
      expect(auth.current, const SignedOut());
    });

    testWidgets('in a browser leaves the app after the sign-in', (
      tester,
    ) async {
      final browser = FakeBrowser(tester, '/');
      await openCode(tester);
      await tester.enterText(field, '12345678');
      await tester.pumpAndSettle();
      expect(browser.history, ['/welcome', '/welcome/email', '/groups']);

      for (var i = 0; i < 3; i++) {
        expect(find.byType(GroupsScreen), findsOneWidget);
        expect(browser.hasLeft, isFalse);
        await browser.back();
      }
      expect(browser.hasLeft, isTrue);
    });

    testWidgets(
      'in a browser never gets stuck at a code page without an address',
      (tester) async {
        final browser = FakeBrowser(tester, '/');
        await openCode(tester);
        await tap(tester, find.text('Use another address'));
        expect(browser.history, [
          '/welcome',
          '/welcome/email',
          '/welcome/code',
          '/welcome/email',
        ]);

        // A reload.
        await tester.pumpWidget(const SizedBox());
        await openApp(tester, auth: auth, url: '/welcome/email');
        for (var i = 0; i < 4; i++) {
          expect(browser.hasLeft, isFalse);
          expect(find.byType(CodeScreen), findsNothing);
          await browser.back();
        }
        expect(browser.hasLeft, isTrue);
      },
    );

    testWidgets('in a browser leaves the app after sign-in and sign-out', (
      tester,
    ) async {
      final browser = FakeBrowser(tester, '/');
      await openCode(tester);
      await tap(tester, find.text('Use another address'));
      await tester.enterText(field, _ben);
      await pressEnter(tester);
      await tester.enterText(field, '12345678');
      await tester.pumpAndSettle();
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(browser.history, hasLength(6));

      for (var i = 0; i < 6; i++) {
        expect(browser.hasLeft, isFalse);
        expect(find.byType(CodeScreen), findsNothing);
        await browser.back();
      }
      expect(browser.hasLeft, isTrue);
    });

    testWidgets('in a browser shows nothing after a sign-out', (tester) async {
      final browser = FakeBrowser(tester, '/account');
      auth.current = _signedIn;
      await openApp(tester, auth: auth, url: '/account');
      await auth.signOut();
      await tester.pumpAndSettle();

      await browser.back();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(AccountScreen, skipOffstage: false), findsNothing);
      await browser.back();
      expect(browser.hasLeft, isTrue);
    });
  });

  group('the language', () {
    testWidgets('changes at once and stays after a restart', (tester) async {
      final notes = <String, String>{};
      await openApp(tester, auth: auth, preferences: notes);

      await tap(tester, find.text('Deutsch'));
      expect(find.text('Weiter mit E-Mail'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await openApp(tester, auth: auth, preferences: notes);
      expect(find.text('Weiter mit E-Mail'), findsOneWidget);

      await tap(tester, find.text('English'));
      expect(find.text('Continue with email'), findsOneWidget);
    });

    testWidgets('changes in the middle of the sign-in without losing it', (
      tester,
    ) async {
      await openCode(tester, size: _desktop);
      auth.failure = const SignInFailure(SignInProblem.offline);
      await tester.enterText(field, '12345678');
      await tester.pumpAndSettle();

      await tap(tester, find.text('Deutsch'));

      expect(find.text('Schau in deine E-Mails'), findsOneWidget);
      expect(find.textContaining('Keine Verbindung'), findsOneWidget);
      expect(find.text(_mara), findsOneWidget);
      expect(typed(tester), '12345678');
    });

    testWidgets('says which one is chosen', (tester) async {
      final handle = tester.ensureSemantics();
      await openApp(tester, auth: auth, locale: const Locale('de'));

      expect(
        tester.getSemantics(find.text('Deutsch')),
        isSemantics(label: 'Deutsch', isButton: true, isSelected: true),
      );
      expect(
        tester.getSemantics(find.text('English')),
        isSemantics(label: 'English', isButton: true, isSelected: false),
      );
      handle.dispose();
    });
  });

  group('the layout', () {
    testWidgets('changes at 1200 px and keeps what is typed', (tester) async {
      await openEmail(tester, size: const Size(1199, 800));
      expect(find.text('Split bills.\nStay friends.'), findsNothing);
      expect(tester.getSize(field).width, FormFrame.maxWidth);
      await tester.enterText(field, _mara);

      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();
      expect(find.text('Split bills.\nStay friends.'), findsOneWidget);
      expect(typed(tester), _mara);
      expect(tester.testTextInput.isVisible, isTrue);

      await pressEnter(tester);
      await tester.enterText(field, '1234');
      tester.view.physicalSize = _phone;
      await tester.pumpAndSettle();
      expect(find.text(_mara), findsOneWidget);
      expect(typed(tester), '1234');
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('the example is one short sentence for screen readers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await openApp(tester, auth: auth);

      expect(find.text('Example'), findsOneWidget);
      expect(find.text('Alex'), findsOneWidget);
      expect(
        find.semantics.byLabel('Example: a list that shows who owes whom'),
        findsOne,
      );
      expect(find.semantics.byLabel(RegExp('Alex|Kim|€')), findsNothing);
      handle.dispose();
    });

    for (final (size, titles) in [
      (_phone, ['FairNex', 'What is your email address?', 'Check your email']),
      (_desktop, ['Welcome to FairNex', 'Check your email']),
    ]) {
      testWidgets(
        'screen readers get the title of every step, ${size.width} px',
        (tester) async {
          final handle = tester.ensureSemantics();
          await openApp(tester, auth: auth, size: size);
          for (final title in titles) {
            expect(
              find.semantics.byPredicate(
                (node) =>
                    node.label == title &&
                    node.flagsCollection.isHeader &&
                    node.flagsCollection.namesRoute,
              ),
              findsOne,
              reason: title,
            );
            if (title == titles.last) break;
            if (field.evaluate().isNotEmpty) {
              await tester.enterText(field, _mara);
            }
            await tap(tester, mainButton);
          }
          handle.dispose();
        },
      );
    }

    for (final size in const [
      Size(320, 640),
      Size(640, 360),
      Size(800, 1000),
      Size(1200, 700),
    ]) {
      testWidgets(
        'fits ${size.width} x ${size.height} in German with 200% text',
        (tester) async {
          const german = Locale('de');
          // An overflow fails the test by itself.
          await openApp(
            tester,
            auth: FakeAuthRepository(const SignedOut(endedByServer: true)),
            size: size,
            locale: german,
            textScale: 2,
          );
          expect(find.text('Du wurdest abgemeldet'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());

          await openEmail(tester, size: size, locale: german, textScale: 2);
          await tester.enterText(field, 'mara');
          await pressEnter(tester);
          expect(find.textContaining('Tippfehler'), findsOneWidget);

          await tester.enterText(field, _longAddress);
          await pressEnter(tester);
          await tester.pump(const Duration(minutes: 2));
          await tap(tester, find.text('Neuen Code senden'));
          expect(find.textContaining('Nur der neueste'), findsOneWidget);
          auth.failure = const SignInFailure(SignInProblem.wrongOrExpiredCode);
          await tester.enterText(field, '12345678');
          await tester.pumpAndSettle();
          expect(find.textContaining('falsch oder zu alt'), findsOneWidget);
          await tap(tester, mainButton);
        },
      );
    }

    for (final brightness in Brightness.values) {
      for (final width in [390.0, 800.0, 1440.0]) {
        testWidgets('is accessible at $width px, ${brightness.name}', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          Future<void> check() async {
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
          }

          final size = Size(width, 960);
          await openApp(
            tester,
            auth: FakeAuthRepository(const SignedOut(endedByServer: true)),
            size: size,
            brightness: brightness,
          );
          await check();
          await tester.pumpWidget(const SizedBox());

          await openApp(tester, auth: auth, size: size, brightness: brightness);
          await check();
          if (field.evaluate().isEmpty) await tap(tester, mainButton);
          await tester.enterText(field, 'mara');
          await pressEnter(tester);
          await check();

          await tester.enterText(field, _mara);
          await pressEnter(tester);
          await check();
          await tester.pump(const Duration(minutes: 2));
          auth.failure = const SignInFailure(SignInProblem.offline);
          await tap(tester, find.text('Send a new code'));
          await tester.enterText(field, '1234');
          await tap(tester, mainButton);
          await check();
          handle.dispose();
        });
      }
    }
  });
}
