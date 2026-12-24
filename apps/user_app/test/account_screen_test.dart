import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/config/app_version.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/account/presentation/licences_screen.dart';
import 'package:user_app/features/account/presentation/sync_status_view.dart';
import 'package:user_app/features/auth/domain/account_state.dart';

import 'support/accessibility.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/open_app.dart';
import 'support/sync_device.dart';

const _phone = Size(390, 844);
const _tablet = Size(800, 1000);
const _desktop = Size(1440, 960);

void main() {
  late FakeSyncServer server;
  late FakeAuthRepository auth;

  /// What the page with the licences finds.
  late Stream<LicenseEntry> Function() licences;

  setUpAll(() => LicenseRegistry.addLicense(() => licences()));

  setUp(
    () => licences = () => Stream.fromIterable(const [
      LicenseEntryWithLineBreaks(['drift', 'Angle'], 'MIT License'),
      LicenseEntryWithLineBreaks(['drift'], 'Second licence'),
      LicenseEntryWithLineBreaks(['zlib'], 'zlib License'),
    ]),
  );

  setUp(() {
    server = FakeSyncServer()..setUpProfile('fake-user', name: 'Mara Weiß');
    auth = FakeAuthRepository(const SignedIn('fake-user', canSync: true))
      ..email = 'mara@example.com';
  });

  Future<void> open(
    WidgetTester tester, {
    String url = '/account',
    Size size = _phone,
    Locale locale = const Locale('en'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    Map<String, String>? preferences,
  }) => openApp(
    tester,
    auth: auth,
    server: server,
    url: url,
    size: size,
    locale: locale,
    textScale: textScale,
    brightness: brightness,
    preferences: preferences,
  );

  final page = find.byType(AccountScreen);
  Finder onPage(Finder matching) =>
      find.descendant(of: page, matching: matching);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final size in [_phone, _tablet, _desktop]) {
    testWidgets('shows who is signed in and what is set, ${size.width} px', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, size: size);

      expect(onPage(find.text('MW')), findsOneWidget);
      expect(onPage(find.text('Mara Weiß')), findsOneWidget);
      expect(onPage(find.text('mara@example.com')), findsOneWidget);
      expect(find.byType(SyncStatusCard), findsOneWidget);
      expect(
        find.text('FairNex $appVersion · Open source (AGPL-3.0)'),
        findsOneWidget,
      );
      for (final (label, value) in const [
        ('Language', 'Same as this device'),
        ('Default currency', 'EUR (€)'),
      ]) {
        expect(
          tester.getSemantics(find.widgetWithText(SettingsTile, label)),
          isSemantics(label: '$label\n$value', isButton: true),
        );
      }
      handle.dispose();
    });
  }

  testWidgets('leaves the address out when nobody knows it', (tester) async {
    auth.email = null;
    for (final size in [_phone, _desktop]) {
      await open(tester, size: size);
      expect(find.textContaining('@'), findsNothing);
      expect(onPage(find.text('Mara Weiß')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('has two columns from 1200 px', (tester) async {
    await open(tester, size: const Size(1199, 900));
    Rect card(String title) =>
        tester.getRect(find.widgetWithText(SettingsCard, title));
    Rect status() => tester.getRect(find.byType(SyncStatusCard));
    expect(card('Preferences').top, greaterThan(status().bottom));
    // Longer rows would be hard to read.
    expect(card('Preferences').width, lessThanOrEqualTo(640));

    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    expect(card('Preferences').left, greaterThan(status().right));
    expect(card('Your data').left, card('Preferences').left);

    tester.view.physicalSize = const Size(2000, 900);
    await tester.pumpAndSettle();
    expect(card('Preferences').width, 728);
  });

  testWidgets('wide windows are read column by column', (tester) async {
    final handle = tester.ensureSemantics();
    server.problem = null;
    await open(tester, size: _desktop);
    // With a button in the left column, lower than the first settings.
    server.problem = SyncProblem.offline;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    const inOrder = [
      'Edit profile',
      'Try again',
      'Language',
      'Default currency',
      'Open-source licences',
      'Sign out on all devices',
      'Sign out',
    ];

    final heard = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.label,
    ].join('\n');
    final places = [
      heard.indexOf('Mara Weiß\nmara@example.com\nEdit profile'),
      for (final words in [
        // The word "Offline" stands in the side panel too.
        'FairNex keeps working',
        'Try again',
        'Preferences',
        'Language',
      ])
        heard.indexOf(words),
      heard.indexOf('Your data'),
    ];
    expect(places, isNot(contains(-1)), reason: heard);
    expect(places, [...places]..sort(), reason: heard);

    final reached = <String>[];
    while (reached.length < inOrder.length) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final focus = FocusManager.instance.primaryFocus!;
      final label = inOrder
          .where(
            (label) =>
                focus.rect.contains(tester.getCenter(onPage(find.text(label)))),
          )
          .firstOrNull;
      // First come the buttons of the side panel.
      if (label == null && reached.isEmpty) continue;
      reached.add('$label');
    }
    expect(reached, inOrder);
    handle.dispose();
  });

  group('the default currency', () {
    testWidgets('of the country is the second one in the list', (tester) async {
      await open(tester, locale: const Locale('en', 'IN'));
      await tap(tester, find.text('Default currency'));

      double top(String currency) =>
          tester.getTopLeft(find.textContaining('$currency ·')).dy;
      expect(top('EUR'), lessThan(top('INR')));
      expect(top('INR'), lessThan(top('AED')));
      expect(find.textContaining('INR ·'), findsOneWidget);
    });

    for (final size in [_phone, _desktop]) {
      testWidgets('is found by name and saved, ${size.width} px', (
        tester,
      ) async {
        await open(tester, size: size);
        await tap(tester, find.text('Default currency'));
        expect(
          find.byType(Dialog),
          size == _phone ? findsNothing : findsOneWidget,
        );

        // Case and accents do not matter.
        await tester.enterText(find.byType(TextField), 'colon');
        await tester.pumpAndSettle();
        expect(find.text('EUR · Euro (€)'), findsNothing);
        await tap(tester, find.textContaining('Costa Rican Colón'));

        expect(currentUrl(tester), '/account');
        expect(find.textContaining('CRC'), findsOneWidget);
        expect(savedProfile(server, 'fake-user'), ('Mara Weiß', 'CRC', null));
      });
    }

    testWidgets('stays when the list is closed', (tester) async {
      await open(tester);
      await tap(tester, find.text('Default currency'));
      await tap(tester, find.byType(CloseButton));

      expect(find.text('EUR (€)'), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    testWidgets('can be changed without a connection', (tester) async {
      await open(tester);
      server.problem = SyncProblem.offline;
      await tap(tester, find.text('Default currency'));
      await tester.enterText(find.byType(TextField), 'usd');
      await tester.pumpAndSettle();
      await tap(tester, find.textContaining('US Dollar'));
      expect(find.textContaining('USD'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);

      server.problem = null;
      await tester.pump(const Duration(minutes: 1, seconds: 15));
      await tester.pumpAndSettle();
      expect(savedProfile(server, 'fake-user'), ('Mara Weiß', 'USD', null));
      expect(find.text('All changes synced'), findsOneWidget);
    });

    testWidgets('says when the device cannot save it', (tester) async {
      await openApp(
        tester,
        auth: auth,
        server: server,
        url: '/account',
        overrides: [
          profileRepositoryProvider.overrideWith(
            (ref) =>
                _FullDevice(ref.watch(currentDatabaseProvider)!, 'fake-user'),
          ),
        ],
      );
      await tap(tester, find.text('Default currency'));
      await tap(tester, find.text('ALL · Albanian Lek'));

      expect(
        find.textContaining('FairNex could not save it on this device'),
        findsOneWidget,
      );
      expect(find.text('EUR (€)'), findsOneWidget);
    });
  });

  testWidgets('a new language counts at once, for this device and for the '
      'server', (tester) async {
    final preferences = <String, String>{};
    await open(tester, preferences: preferences);
    await tap(tester, find.text('Language'));
    await tap(tester, find.text('Deutsch'));

    expect(find.widgetWithText(AppBar, 'Konto'), findsOneWidget);
    expect(find.text('Deutsch'), findsOneWidget);
    expect(savedProfile(server, 'fake-user'), ('Mara Weiß', 'EUR', 'de'));
    await tester.pumpWidget(const SizedBox());

    // The next start.
    await open(tester, preferences: preferences);
    expect(find.widgetWithText(AppBar, 'Konto'), findsOneWidget);

    await tap(tester, find.text('Sprache'));
    await tap(tester, find.text('Wie auf diesem Gerät'));
    expect(find.widgetWithText(AppBar, 'Account'), findsOneWidget);
    expect(savedProfile(server, 'fake-user'), ('Mara Weiß', 'EUR', null));
  });

  group('the licences', () {
    for (final size in [_phone, _desktop]) {
      testWidgets('open and lead back, ${size.width} px', (tester) async {
        await open(tester, size: size);
        await tap(tester, find.text('Open-source licences'));

        expect(find.byType(LicencesScreen), findsOneWidget);
        expect(currentUrl(tester), '/account/licences');
        expect(
          find.text('FairNex $appVersion · Open source (AGPL-3.0)'),
          findsOneWidget,
        );
        // By name, whatever the case.
        double top(String name) => tester.getTopLeft(find.text(name)).dy;
        expect(top('Angle'), lessThan(top('drift')));
        expect(top('drift'), lessThan(top('zlib')));

        await tap(tester, find.text('drift'));
        expect(
          find.byType(Dialog),
          size == _phone ? findsNothing : findsOneWidget,
        );
        expect(find.text('MIT License'), findsOneWidget);
        expect(find.text('Second licence'), findsOneWidget);
        expect(find.text('zlib License'), findsNothing);

        // "Back" on Android closes only the texts.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('MIT License'), findsNothing);
        expect(currentUrl(tester), '/account/licences');
        await tap(tester, find.byType(BackButton));
        expect(page, findsOneWidget);
        expect(currentUrl(tester), '/account');
      });
    }

    testWidgets('have rows that are not too long', (tester) async {
      await open(tester, url: '/account/licences', size: _desktop);
      expect(tester.getSize(find.byType(SettingsTile).first).width, 628);
    });

    testWidgets('that are long can be read with the keyboard', (tester) async {
      licences = () => Stream.value(
        LicenseEntryWithLineBreaks(const [
          'drift',
        ], [for (var i = 1; i <= 99; i++) 'Paragraph $i.'].join('\n\n')),
      );
      await open(tester, url: '/account/licences', size: _desktop);
      await tap(tester, find.text('drift'));
      expect(find.text('Paragraph 1.').hitTestable(), findsOneWidget);

      // In a browser the arrow keys do the same.
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
      expect(find.text('Paragraph 1.').hitTestable(), findsNothing);
    });

    testWidgets('say when they cannot be loaded, and try again', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final answer = Completer<LicenseEntry>();
      final works = licences;
      licences = () => Stream.fromFuture(answer.future);
      // A ring turns, so the page does not settle.
      await open(tester);
      await tester.ensureVisible(find.text('Open-source licences'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open-source licences'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.getSemantics(find.text('Loading the licences')),
        isSemantics(label: 'Loading the licences', isLiveRegion: true),
      );

      answer.completeError(StateError('offline'));
      await tester.pumpAndSettle();
      const failed =
          'The licences could not be loaded. Check your internet and try again.';
      expect(
        tester.getSemantics(find.text(failed)),
        isSemantics(label: failed, isLiveRegion: true),
      );
      await expectAccessible(tester);

      licences = works;
      await tap(tester, find.text('Try again'));
      expect(find.text('zlib'), findsOneWidget);
      handle.dispose();
    });

    for (final size in const [
      Size(320, 640),
      Size(640, 360),
      Size(1200, 700),
    ]) {
      testWidgets(
        'fit ${size.width} x ${size.height} in German with 200% text',
        (tester) async {
          await open(
            tester,
            url: '/account/licences',
            size: size,
            locale: const Locale('de'),
            textScale: 2,
          );
          await tap(tester, find.text('drift'));
          expect(find.text('MIT License'), findsOneWidget);
        },
      );
    }

    for (final brightness in Brightness.values) {
      for (final size in [_phone, _desktop]) {
        testWidgets('are accessible at ${size.width} px, ${brightness.name}', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await open(
            tester,
            url: '/account/licences',
            size: size,
            brightness: brightness,
          );
          expect(pageTitle('Open-source licences'), findsOne);
          await expectAccessible(tester);
          await tap(tester, find.text('drift'));
          await expectAccessible(tester);
          expect(pageTitle('drift'), findsOne);
          handle.dispose();
        });
      }
    }
  });

  testWidgets('the person in the side panel leads to the page', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, url: '/groups', size: _desktop);
    final card = find.byType(PersonCard);
    expect(
      tester.getSemantics(card),
      isSemantics(label: 'Mara Weiß\nmara@example.com', isButton: true),
    );

    await tap(tester, card);
    expect(page, findsOneWidget);
    expect(currentUrl(tester), '/account');

    // Another name counts there too, at once.
    server.setUpProfile('fake-user', name: 'Mara Schwarz');
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: card, matching: find.text('Mara Schwarz')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('smaller windows have no person outside the page', (
    tester,
  ) async {
    for (final size in [_phone, _tablet]) {
      await open(tester, url: '/groups', size: size);
      expect(find.byType(PersonCard), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final size in [_phone, _desktop]) {
    testWidgets('everything works with the keyboard, ${size.width} px', (
      tester,
    ) async {
      await open(tester, size: size);

      /// Presses Tab until [target] has the focus, and then Enter.
      Future<void> press(Finder target) async {
        final center = tester.getCenter(target);
        for (var i = 0; i < 30; i++) {
          final focus = FocusManager.instance.primaryFocus!;
          if (focus is! FocusScopeNode && focus.rect.contains(center)) break;
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      }

      await press(
        size == _phone
            ? find.byTooltip('Edit profile')
            : find.text('Edit profile'),
      );
      expect(currentUrl(tester), '/account/profile');
      await tap(tester, find.byType(CloseButton));

      for (final (row, title) in const [
        ('Language', 'Deutsch'),
        ('Default currency', 'Search by name or code'),
        ('Sign out on all devices', 'Sign out on all devices?'),
        ('Sign out', 'Sign out?'),
      ]) {
        await press(find.text(row));
        expect(find.text(title), findsOneWidget, reason: row);
        // Escape closes lists and the question, on phones too.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        if (find.byType(CloseButton).evaluate().isNotEmpty) {
          await tap(tester, find.byType(CloseButton));
        }
        expect(find.text(title), findsNothing, reason: row);
      }

      await press(find.text('Open-source licences'));
      expect(currentUrl(tester), '/account/licences');
    });
  }

  for (final size in const [Size(320, 640), Size(640, 360), Size(1200, 700)]) {
    testWidgets(
      'fits ${size.width} x ${size.height} in German with 200% text',
      (tester) async {
        server.setUpProfile(
          'fake-user',
          name: 'Maximiliane Freifrau von Hohenstein-Schwarzenberg',
        );
        auth.email = 'maximiliane.von.hohenstein@verwaltung.example.com';
        // An overflow fails the test by itself.
        await open(
          tester,
          size: size,
          locale: const Locale('de'),
          textScale: 2,
        );
        await tester.ensureVisible(find.textContaining('AGPL-3.0'));
        await tester.pumpAndSettle();
      },
    );
  }

  for (final brightness in Brightness.values) {
    for (final size in [_phone, _tablet, _desktop]) {
      testWidgets('is accessible at ${size.width} px, ${brightness.name}', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await open(tester, size: size, brightness: brightness);
        await expectAccessible(tester);
        expect(pageTitle('Account'), findsOne);
        handle.dispose();
      });
    }
  }
}

/// Reads, but has no space to save anything.
class _FullDevice extends ProfileRepository {
  _FullDevice(super.database, super.userId);

  @override
  Future<void> save({
    String? displayName,
    String? defaultCurrency,
    String? locale,
  }) => throw StateError('No space');
}
