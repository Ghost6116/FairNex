import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/account/presentation/edit_profile_screen.dart';
import 'package:user_app/features/account/presentation/profile_setup_screen.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/friends/presentation/friends_screen.dart';

import 'support/accessibility.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/open_app.dart';
import 'support/sync_device.dart';

const _phone = Size(390, 844);
const _tablet = Size(800, 1100);
const _desktop = Size(1440, 960);

const _failed =
    'That did not work. FairNex could not save it on this device. Try again.';

void main() {
  late FakeSyncServer server;
  late FakeAuthRepository auth;

  setUp(() {
    server = FakeSyncServer();
    auth = FakeAuthRepository(const SignedIn('fake-user', canSync: true))
      ..email = 'mara@example.com';
  });

  Future<void> open(
    WidgetTester tester,
    String url, {
    Size size = _phone,
    Locale locale = const Locale('en', 'DE'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    List<Override> overrides = const [],
  }) => openApp(
    tester,
    auth: auth,
    server: server,
    url: url,
    size: size,
    locale: locale,
    textScale: textScale,
    brightness: brightness,
    overrides: overrides,
  );

  final name = find.widgetWithText(LabeledField, 'Full name');
  bool nameHasFocus(WidgetTester tester) => tester
      .widget<EditableText>(
        find.descendant(of: name, matching: find.byType(EditableText)),
      )
      .focusNode
      .hasFocus;

  /// Presses the main button, without waiting for what it does.
  Future<void> press(WidgetTester tester, String label) async {
    final button = find.widgetWithText(ProgressButton, label);
    // Otherwise the page scrolls back to the field. The font of the tests is so wide that the button can be
    // below the end of the window.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
  }

  Future<void> choose(WidgetTester tester, String field, String option) async {
    final select = find.widgetWithText(SelectField, field);
    await tester.ensureVisible(select);
    await tester.pumpAndSettle();
    await tester.tap(select);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(option),
      200,
      // The search field scrolls too, but sideways.
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .last,
    );
    await tester.ensureVisible(find.text(option));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option));
    await tester.pumpAndSettle();
  }

  group('the profile of somebody new', () {
    for (final size in [_phone, _tablet, _desktop]) {
      testWidgets('is saved and leads on, ${size.width} px', (tester) async {
        await open(tester, '/friends', size: size);
        expect(find.byType(ProfileSetupScreen), findsOneWidget);

        await tester.enterText(name, '  Mara Weiß ');
        await tester.pumpAndSettle();
        // The avatar shows it at once.
        expect(find.text('MW'), findsOneWidget);
        await choose(tester, 'Default currency', 'GBP · British Pound (£)');
        await press(tester, 'Continue');
        await tester.pumpAndSettle();

        expect(find.byType(FriendsScreen), findsOneWidget);
        expect(currentUrl(tester), '/friends');
        expect(savedProfile(server, 'fake-user'), ('Mara Weiß', 'GBP', null));
      });
    }

    for (final (locale, currency) in const [
      (Locale('en', 'IE'), 'EUR · Euro (€)'),
      (Locale('en', 'IN'), 'INR · Indian Rupee (₹)'),
      (Locale('de', 'CH'), 'CHF · Schweizer Franken'),
    ]) {
      testWidgets('starts with the currency of the country: $locale', (
        tester,
      ) async {
        await open(tester, '/groups', locale: locale);
        expect(find.text(currency), findsOneWidget);
      });
    }

    testWidgets('asks for a currency when the device names no country', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, '/groups', locale: const Locale('en'));
      expect(find.text('Choose a currency'), findsOneWidget);
      await tester.enterText(name, 'Mara');

      await press(tester, 'Continue');
      await tester.pumpAndSettle();

      const question = 'Choose the currency that you use most.';
      expect(find.byType(ProfileSetupScreen), findsOneWidget);
      expect(find.text(question), findsOneWidget);
      expect(
        tester.getSemantics(find.text(question)),
        isSemantics(label: question, isLiveRegion: true),
      );
      expect(nameHasFocus(tester), isFalse);
      // The field with the problem has the focus, so Enter opens the list.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ALL · Albanian Lek'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);

      await press(tester, 'Continue');
      await tester.pumpAndSettle();
      expect(savedProfile(server, 'fake-user'), ('Mara', 'ALL', null));
      expect(currentUrl(tester), '/groups');
      handle.dispose();
    });

    testWidgets('says what is wrong with the name', (tester) async {
      await open(tester, '/groups');
      for (final (typed, problem) in [
        ('', 'Enter your name.'),
        ('   ', 'Enter your name.'),
        // Nobody could see it. It comes with texts from web pages.
        ('\u200b\u2060', 'Enter your name.'),
        ('x' * 51, 'Your name can have at most 50 characters.'),
      ]) {
        await tester.enterText(name, typed);
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();
        expect(find.text(problem), findsNothing);

        await press(tester, 'Continue');
        await tester.pumpAndSettle();
        expect(find.text(problem), findsOneWidget);
      }
      expect(server.requests, isEmpty);

      await tester.enterText(name, 'x' * 50);
      await tester.pumpAndSettle();
      expect(find.textContaining('at most 50'), findsNothing);
      await press(tester, 'Continue');
      await tester.pumpAndSettle();
      expect(savedProfile(server, 'fake-user'), ('x' * 50, 'EUR', null));
    });

    testWidgets('lets the person type on after an error', (tester) async {
      // Wide enough for the whole form.
      await open(tester, '/groups', size: _tablet);
      await tester.tap(name);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ProgressButton));
      await tester.pumpAndSettle();
      expect(find.text('Enter your name.'), findsOneWidget);
      expect(nameHasFocus(tester), isTrue);

      tester.testTextInput.enterText('Mara');
      await tester.pumpAndSettle();
      expect(find.text('Enter your name.'), findsNothing);
      expect(tester.widget<LabeledField>(name).controller!.text, 'Mara');
    });

    testWidgets('starts with what the server knows', (tester) async {
      server.profileOf('fake-user')['display_name'] = 'Mara';
      await open(tester, '/groups');

      expect(tester.widget<LabeledField>(name).controller!.text, 'Mara');
      await press(tester, 'Continue');
      await tester.pumpAndSettle();
      expect(savedProfile(server, 'fake-user'), ('Mara', 'EUR', null));
    });

    testWidgets('works without a connection', (tester) async {
      await open(tester, '/friends');
      server.problem = SyncProblem.offline;
      await tester.enterText(name, 'Mara');
      await press(tester, 'Continue');
      await tester.pumpAndSettle();
      expect(find.byType(FriendsScreen), findsOneWidget);
      expect(savedProfile(server, 'fake-user'), (null, null, null));

      server.problem = null;
      await tester.pump(const Duration(minutes: 1, seconds: 15));
      await tester.pumpAndSettle();
      expect(savedProfile(server, 'fake-user'), ('Mara', 'EUR', null));
      expect(find.byType(FriendsScreen), findsOneWidget);
    });

    testWidgets('is sent once, also after two quick taps', (tester) async {
      await open(tester, '/groups');
      await tester.enterText(name, 'Mara');

      await press(tester, 'Continue');
      await tester.tap(find.byType(ProgressButton));
      await tester.pumpAndSettle();

      expect(server.requests, hasLength(1));
      expect(currentUrl(tester), '/groups');
    });

    testWidgets('says when the device cannot save it, and can try again', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      late _BrokenProfiles profiles;
      await open(
        tester,
        '/groups',
        overrides: [
          profileRepositoryProvider.overrideWith(
            (ref) => profiles = _BrokenProfiles(
              ref.watch(currentDatabaseProvider)!,
              'fake-user',
            ),
          ),
        ],
      );
      await tester.enterText(name, 'Mara');
      final answer = Completer<void>();
      profiles.answer = answer.future;
      await press(tester, 'Continue');
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel('Saving'), findsOneWidget);

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileSetupScreen), findsOneWidget);
      expect(
        tester.getSemantics(find.text(_failed)),
        isSemantics(label: _failed, isLiveRegion: true),
      );
      expect(tester.widget<LabeledField>(name).controller!.text, 'Mara');

      profiles.isBroken = false;
      await press(tester, 'Continue');
      await tester.pumpAndSettle();
      expect(currentUrl(tester), '/groups');
      handle.dispose();
    });

    testWidgets('shows the email address, but not as something to change', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, '/groups');

      expect(
        tester.getSemantics(find.text('mara@example.com')),
        isSemantics(
          label: 'Email',
          value: 'mara@example.com',
          isTextField: false,
          isButton: false,
          isFocusable: false,
        ),
      );
      expect(
        find.text('You sign in with this address. Friends do not see it.'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('leaves the address out when nobody knows it', (tester) async {
      auth.email = null;
      await open(tester, '/groups');
      expect(find.byType(ReadOnlyField), findsNothing);
      expect(find.text('Email'), findsNothing);
    });

    testWidgets('changes the language at once and keeps what was typed', (
      tester,
    ) async {
      await open(tester, '/groups');
      await tester.enterText(name, 'Mara');
      await choose(tester, 'Language', 'Deutsch');

      expect(find.text('Richte dein Profil ein'), findsOneWidget);
      expect(find.text('Mara'), findsOneWidget);
      await press(tester, 'Weiter');
      await tester.pumpAndSettle();
      expect(savedProfile(server, 'fake-user'), ('Mara', 'EUR', 'de'));
    });

    testWidgets('gets the language that was chosen on the welcome page', (
      tester,
    ) async {
      auth = FakeAuthRepository();
      await open(tester, '/groups');
      await tester.tap(find.text('Deutsch'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'mara@example.com');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '12345678');
      await tester.pumpAndSettle();
      expect(find.byType(ProfileSetupScreen), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Mara');
      await press(tester, 'Weiter');
      await tester.pumpAndSettle();
      expect(savedProfile(server, 'fake-user'), ('Mara', 'EUR', 'de'));
    });

    testWidgets('a wide window reads one field after the other, each with its '
        'error', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, '/groups', size: _desktop);
      await press(tester, 'Continue');
      await tester.pumpAndSettle();

      final heard = [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          '${node.label} ${node.value}',
      ].join('\n');
      final places = [
        for (final words in [
          'Full name',
          'Enter your name.',
          'mara@example.com',
          'Friends do not see it.',
          'Default currency',
          'Same as this device',
        ])
          heard.indexOf(words),
      ];
      expect(places, isNot(contains(-1)), reason: heard);
      expect(places, [...places]..sort(), reason: heard);
      handle.dispose();
    });

    testWidgets('large text gets the whole width of a wide window', (
      tester,
    ) async {
      double widthOf(String label) =>
          tester.getSize(find.widgetWithText(SelectField, label)).width;
      await open(tester, '/groups', size: _desktop);
      final half = widthOf('Default currency');
      await tester.pumpWidget(const SizedBox());

      await open(tester, '/groups', size: _desktop, textScale: 2);
      expect(widthOf('Default currency'), greaterThan(2 * half));
    });

    testWidgets('keeps text and focus when the window changes', (tester) async {
      await open(tester, '/groups', size: _desktop);
      await tester.tap(name);
      await tester.enterText(name, 'Mara');
      await tester.pumpAndSettle();

      for (final size in [_phone, _tablet, _desktop]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(tester.widget<LabeledField>(name).controller!.text, 'Mara');
        expect(nameHasFocus(tester), isTrue, reason: '$size');
      }
    });

    testWidgets('can be filled in with the keyboard alone', (tester) async {
      await open(tester, '/groups', size: _desktop);
      Future<void> pressKey(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      // "Sign out" is above the form.
      await pressKey(LogicalKeyboardKey.tab);
      await pressKey(LogicalKeyboardKey.tab);
      expect(nameHasFocus(tester), isTrue);
      tester.testTextInput.enterText('Mara');
      await tester.pumpAndSettle();

      await pressKey(LogicalKeyboardKey.tab);
      await pressKey(LogicalKeyboardKey.space);
      expect(find.byType(Dialog), findsOneWidget);
      await pressKey(LogicalKeyboardKey.escape);
      expect(find.byType(Dialog), findsNothing);

      await pressKey(LogicalKeyboardKey.tab);
      await pressKey(LogicalKeyboardKey.tab);
      await pressKey(LogicalKeyboardKey.enter);
      expect(currentUrl(tester), '/groups');
      expect(savedProfile(server, 'fake-user'), ('Mara', 'EUR', null));
    });
  });

  group('"Edit profile"', () {
    setUp(() => server.setUpProfile('fake-user'));

    testWidgets('is a page on phones and a dialog from 600 px', (tester) async {
      await open(tester, '/account');
      await tester.tap(find.byTooltip('Edit profile'));
      await tester.pumpAndSettle();
      expect(currentUrl(tester), '/account/profile');
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(currentUrl(tester), '/account');
      await tester.pumpWidget(const SizedBox());

      await open(tester, '/account', size: _desktop);
      await tester.tap(find.text('Edit profile'));
      await tester.pumpAndSettle();
      expect(currentUrl(tester), '/account/profile');
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(AccountScreen), findsOneWidget);
    });

    for (final size in [_phone, _desktop]) {
      testWidgets('saves and closes, ${size.width} px', (tester) async {
        // Opened by its address, as after a reload.
        await open(tester, '/account/profile', size: size);
        await tester.enterText(name, 'Mara Weiß');
        await choose(tester, 'Default currency', 'ALL · Albanian Lek');
        expect(savedProfile(server, 'fake-user'), ('Mara', 'EUR', null));

        await press(tester, 'Save');
        await tester.pumpAndSettle();

        expect(find.byType(EditProfileScreen), findsNothing);
        expect(currentUrl(tester), '/account');
        expect(find.text('Mara Weiß'), findsWidgets);
        expect(savedProfile(server, 'fake-user'), ('Mara Weiß', 'ALL', null));
      });
    }

    testWidgets('saves with Enter', (tester) async {
      await open(tester, '/account/profile');
      await tester.enterText(name, 'Mara Weiß');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(currentUrl(tester), '/account');
      expect(savedProfile(server, 'fake-user'), ('Mara Weiß', 'EUR', null));
    });

    testWidgets('changes nothing when it is cancelled', (tester) async {
      await open(tester, '/account/profile', size: _desktop);
      await tester.enterText(name, 'Somebody else');
      await choose(tester, 'Default currency', 'ALL · Albanian Lek');
      // A click next to the dialog must not throw away what was typed.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(EditProfileScreen), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(currentUrl(tester), '/account');
      expect(find.text('Mara'), findsWidgets);
      expect(find.text('EUR (€)'), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    testWidgets('follows another device until somebody types', (tester) async {
      await open(tester, '/account/profile');

      /// Another device saves [name], and this one hears of it.
      Future<void> renameElsewhere(String name) async {
        server.setUpProfile('fake-user', name: name);
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
      }

      String typed() => tester.widget<LabeledField>(name).controller!.text;
      await renameElsewhere('Mara Weiß');
      expect(typed(), 'Mara Weiß');

      await tester.enterText(name, 'Mara W.');
      await renameElsewhere('Mara Schwarz');
      expect(typed(), 'Mara W.');
    });

    for (final size in [_phone, _tablet, _desktop]) {
      testWidgets(
        'opened by its address, it has the keyboard, ${size.width} px',
        (tester) async {
          await open(tester, '/account/profile', size: size);
          for (var i = 0; i < 3; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            final focus = FocusManager.instance.primaryFocus!.context!;
            expect(
              focus.findAncestorWidgetOfExactType<EditProfileScreen>(),
              isNotNull,
            );
          }
        },
      );
    }

    testWidgets('can be used with the keyboard alone', (tester) async {
      await open(tester, '/account/profile', size: _desktop);
      for (var i = 0; i < 20 && !nameHasFocus(tester); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(nameHasFocus(tester), isTrue);

      // Escape does not throw away what was typed. Currency, language and then "Cancel" does.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(currentUrl(tester), '/account/profile');
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(currentUrl(tester), '/account');
    });
  });

  /// The pages with their address, with what to open on them, and with their title.
  final pages = [
    ('setup', '/groups', null, 'Set up your profile'),
    ('edit', '/account/profile', null, 'Edit profile'),
    (
      'currencies',
      '/account/profile',
      const ['Default currency', 'Standard\u00adwährung'],
      'Default currency',
    ),
    (
      'languages',
      '/account/profile',
      const ['Language', 'Sprache'],
      'Language',
    ),
  ];

  Future<void> openPage(
    WidgetTester tester,
    String url,
    List<String>? field, {
    required Size size,
    Locale locale = const Locale('en', 'DE'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    if (url != '/groups') server.setUpProfile('fake-user');
    await open(
      tester,
      url,
      size: size,
      locale: locale,
      textScale: textScale,
      brightness: brightness,
    );
    if (field == null) return;
    final select = find.widgetWithText(
      SelectField,
      locale.languageCode == 'de' ? field.last : field.first,
    );
    await tester.ensureVisible(select);
    await tester.pumpAndSettle();
    await tester.tap(select);
    await tester.pumpAndSettle();
  }

  for (final (page, url, field, title) in pages) {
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
            url,
            field,
            size: size,
            locale: const Locale('de', 'DE'),
            textScale: 2,
          );
          expect(find.text(title), findsNothing);

          // With an error too, which makes the form longer. The button can be reached.
          if (field != null) return;
          await tester.enterText(find.byType(TextField), '');
          FocusManager.instance.primaryFocus!.unfocus();
          await tester.pumpAndSettle();
          final button = find.byType(ProgressButton);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(find.text('Gib deinen Namen ein.'), findsOneWidget);
        },
      );
    }

    for (final brightness in Brightness.values) {
      for (final size in [_phone, _desktop]) {
        testWidgets(
          '$page is accessible at ${size.width} px, ${brightness.name}',
          (tester) async {
            final handle = tester.ensureSemantics();
            await openPage(
              tester,
              url,
              field,
              size: size,
              brightness: brightness,
            );
            await expectAccessible(tester);
            expect(pageTitle(title), findsOne);

            if (field == null) {
              await tester.enterText(find.byType(TextField), '');
              await tester.tap(find.byType(ProgressButton));
              await tester.pumpAndSettle();
              expect(find.text('Enter your name.'), findsOneWidget);
              await expectAccessible(tester);
            }
            handle.dispose();
          },
        );
      }
    }
  }
}

/// A device that is full.
class _BrokenProfiles extends ProfileRepository {
  _BrokenProfiles(super.database, super.userId);

  bool isBroken = true;
  Future<void>? answer;

  @override
  Future<void> save({
    String? displayName,
    String? defaultCurrency,
    String? locale,
  }) async {
    await answer;
    if (isBroken) throw StateError('No space');
    await super.save(
      displayName: displayName,
      defaultCurrency: defaultCurrency,
      locale: locale,
    );
  }
}
