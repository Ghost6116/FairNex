import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/shown_sync_status.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/account/presentation/sync_status_view.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/presentation/email_screen.dart';

import 'support/accessibility.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/fake_sync_status.dart';
import 'support/open_app.dart';
import 'support/sync_device.dart';

const _phone = Size(390, 844);
const _tablet = Size(800, 1000);
const _desktop = Size(1440, 960);

const _refused = RejectedChange(
  OutboxKind.profile,
  'fake-user',
  'invalid_payload',
);

/// Every state with the words of the side panel, and the title and the text of the card. The last sync was two
/// minutes ago.
const _states = [
  (
    'up to date',
    SyncPhase.upToDate,
    0,
    'All changes synced',
    'All changes synced',
    'Last sync 2\u00a0minutes ago',
    AppIcons.check,
  ),
  (
    'syncing',
    SyncPhase.syncing,
    1,
    'Syncing…',
    'Syncing…',
    'Last sync 2\u00a0minutes ago',
    AppIcons.sync,
  ),
  (
    'offline',
    SyncPhase.offline,
    0,
    'Offline',
    'Offline',
    'FairNex keeps working and syncs when the connection is back.\n'
        'Last sync 2\u00a0minutes ago',
    AppIcons.offline,
  ),
  (
    'offline with changes',
    SyncPhase.offline,
    2,
    'Offline. 2\u00a0changes wait on this device.',
    'Offline',
    '2\u00a0changes wait on this device.\nLast sync 2\u00a0minutes ago',
    AppIcons.offline,
  ),
  (
    'busy server',
    SyncPhase.delayed,
    0,
    'The server is busy. FairNex tries again by itself.',
    'The server is busy',
    'FairNex tries again by itself.\nLast sync 2\u00a0minutes ago',
    AppIcons.info,
  ),
  (
    'busy server with a change',
    SyncPhase.delayed,
    1,
    'The server is busy. 1\u00a0change waits on this device.',
    'The server is busy',
    '1\u00a0change waits on this device.\nFairNex tries again by itself.\n'
        'Last sync 2\u00a0minutes ago',
    AppIcons.info,
  ),
  (
    'sign in again',
    SyncPhase.signInAgain,
    1,
    'Sign in again to sync. 1\u00a0change waits on this device.',
    'Sign in again to sync',
    '1\u00a0change waits on this device.\nUntil then, nothing is sent or loaded.',
    AppIcons.warning,
  ),
  (
    'disabled account',
    SyncPhase.accountDisabled,
    0,
    'This account is disabled',
    'This account is disabled',
    'Nothing is sent or loaded any more. You still see what is on this device.',
    AppIcons.warning,
  ),
  (
    'disabled account with changes',
    SyncPhase.accountDisabled,
    2,
    'This account is disabled. 2\u00a0changes wait on this device.',
    'This account is disabled',
    '2\u00a0changes wait on this device.\nNothing is sent or loaded any more. '
        'You still see what is on this device.',
    AppIcons.warning,
  ),
];

void main() {
  /// Opens the Account page, on which the sync stands as [status] says.
  Future<FakeSyncStatus> show(
    WidgetTester tester,
    SyncStatus status, {
    DateTime Function()? clock,
    Size size = _phone,
    Locale locale = const Locale('en'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    final sync = FakeSyncStatus(status);
    await openApp(
      tester,
      url: '/account',
      size: size,
      locale: locale,
      textScale: textScale,
      brightness: brightness,
      overrides: [
        currentSyncStatusProvider.overrideWith(() => sync),
        if (clock != null) clockProvider.overrideWithValue(clock),
      ],
    );
    return sync;
  }

  SyncStatus statusOf(
    SyncPhase phase, {
    int waiting = 0,
    List<RejectedChange> rejected = const [],
  }) => SyncStatus(
    phase: phase,
    waiting: waiting,
    rejected: rejected,
    lastSync: DateTime.now().subtract(const Duration(minutes: 2, seconds: 5)),
  );

  Finder inCard(Finder matching) =>
      find.descendant(of: find.byType(SyncStatusCard), matching: matching);
  Finder inLine(Finder matching) =>
      find.descendant(of: find.byType(SyncStatusLine), matching: matching);

  group('says in its own words, and with an icon, how the sync stands:', () {
    for (final (name, phase, waiting, line, title, text, icon) in _states) {
      testWidgets(name, (tester) async {
        final handle = tester.ensureSemantics();
        await show(tester, statusOf(phase, waiting: waiting), size: _desktop);

        expect(inLine(find.text(line)), findsOneWidget);
        expect(inLine(find.byIcon(icon)), findsOneWidget);
        expect(inCard(find.text(title)), findsOneWidget);
        expect(inCard(find.text(text)), findsOneWidget);
        expect(inCard(find.byIcon(icon)), findsOneWidget);
        // Only what somebody has to do something about interrupts a screen reader.
        expect(
          tester.getSemantics(inCard(find.text(title))),
          isSemantics(
            label: '$title\n$text',
            isLiveRegion: const [
              SyncPhase.signInAgain,
              SyncPhase.accountDisabled,
            ].contains(phase),
          ),
        );
        handle.dispose();
      });
    }

    testWidgets('refused changes', (tester) async {
      final sync = await show(
        tester,
        statusOf(SyncPhase.upToDate, rejected: const [_refused]),
        size: _desktop,
      );

      const words = '1\u00a0change is not saved for the others';
      expect(inLine(find.text(words)), findsOneWidget);
      expect(inCard(find.text(words)), findsOneWidget);
      expect(
        inCard(
          find.text('The server did not accept the change to your profile.'),
        ),
        findsOneWidget,
      );
      expect(find.text('All changes synced'), findsNothing);

      sync.show(statusOf(SyncPhase.offline, rejected: const [_refused]));
      await tester.pumpAndSettle();
      // The person needs to know both.
      expect(inCard(find.text(words)), findsOneWidget);
      expect(inCard(find.text('Offline')), findsOneWidget);
    });
  });

  testWidgets('the line is only in the side panel, on every tab', (
    tester,
  ) async {
    for (final size in [_phone, _tablet]) {
      await show(tester, statusOf(SyncPhase.upToDate), size: size);
      expect(find.byType(SyncStatusLine), findsNothing);
      expect(find.byType(SyncStatusCard), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }

    await show(tester, statusOf(SyncPhase.upToDate), size: _desktop);
    for (final tab in ['Groups', 'Friends', 'Activity']) {
      await tester.tap(find.widgetWithText(ListTile, tab));
      await tester.pumpAndSettle();
      expect(find.byType(SyncStatusLine), findsOneWidget);
      expect(find.byType(SyncStatusCard), findsNothing);
    }
  });

  testWidgets('the last sync gets older while somebody looks', (tester) async {
    final start = DateTime(2026, 12, 23, 12);
    var now = start;
    await show(
      tester,
      SyncStatus(phase: SyncPhase.upToDate, lastSync: start),
      clock: () => now,
    );
    expect(find.text('Last sync just now'), findsOneWidget);

    for (final (age, words) in const [
      (Duration(seconds: 59), 'Last sync just now'),
      (Duration(minutes: 1), 'Last sync 1\u00a0minute ago'),
      (Duration(minutes: 59, seconds: 59), 'Last sync 59\u00a0minutes ago'),
      (Duration(hours: 1), 'Last sync 1\u00a0hour ago'),
      (Duration(hours: 23, minutes: 59), 'Last sync 23\u00a0hours ago'),
      (Duration(days: 1), 'Last sync 1\u00a0day ago'),
      (Duration(days: 3), 'Last sync 3\u00a0days ago'),
    ]) {
      final passed = start.add(age).difference(now);
      now = start.add(age);
      await tester.pump(passed);
      await tester.pump();
      expect(find.text(words), findsOneWidget, reason: '$age');
    }
  });

  testWidgets('says nothing about a last sync before there was one', (
    tester,
  ) async {
    await show(tester, const SyncStatus());

    expect(inCard(find.text('Syncing…')), findsOneWidget);
    expect(find.textContaining('Last sync'), findsNothing);
  });

  group('with the server', () {
    late FakeSyncServer server;

    setUp(() => server = FakeSyncServer()..setUpProfile('fake-user'));

    /// Chooses the Swiss franc on the Account page.
    Future<void> chooseFranc(WidgetTester tester) async {
      await tester.tap(find.text('Default currency'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'chf');
      await tester.pumpAndSettle();
      await tester.tap(find.text('CHF · Swiss Franc'));
      await tester.pumpAndSettle();
    }

    for (final (problem, title) in [
      (SyncProblem.offline, 'Offline'),
      (SyncProblem.later, 'The server is busy'),
    ]) {
      testWidgets('"Try again" asks it at once: ${problem.name}', (
        tester,
      ) async {
        await openApp(tester, server: server, url: '/account');
        server.problem = problem;
        await chooseFranc(tester);
        expect(inCard(find.text(title)), findsOneWidget);
        expect(
          inCard(find.textContaining('1\u00a0change waits on this device.')),
          findsOneWidget,
        );

        // A slow answer: the button says what it does, and does it once.
        final answer = Completer<void>();
        server.answer = answer.future;
        await tester.tap(find.text('Try again'));
        await tester.pump();
        expect(find.text('Trying again'), findsOneWidget);
        expect(
          tester.widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Trying again'),
          ),
          isA<OutlinedButton>().having((b) => b.onPressed, 'onPressed', null),
        );

        server.problem = null;
        answer.complete();
        await tester.pumpAndSettle();
        expect(inCard(find.text('All changes synced')), findsOneWidget);
        expect(savedProfile(server, 'fake-user'), ('Mara', 'CHF', null));
      });
    }

    /// What a screen reader says by itself.
    List<String> spoken() => [
      for (final node
          in find.semantics
              .byPredicate((node) => node.flagsCollection.isLiveRegion)
              .evaluate())
        node.label,
    ];

    testWidgets('a screen reader hears what a press on "Try again" does', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await openApp(tester, server: server, url: '/account');
      server.problem = SyncProblem.offline;
      await chooseFranc(tester);
      // It came by itself, so nobody is interrupted.
      expect(inCard(find.text('Offline')), findsOneWidget);
      expect(spoken(), isEmpty);

      final answer = Completer<void>();
      server.answer = answer.future;
      await tester.tap(find.bySemanticsLabel('Try again to sync'));
      await tester.pump();
      expect(spoken(), [startsWith('Syncing…')]);

      // Still offline: that is news too.
      answer.complete();
      await tester.pump();
      await tester.pump();
      expect(spoken(), [startsWith('Offline')]);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(spoken(), isEmpty);
      handle.dispose();
    });

    testWidgets('every button has a name of its own', (tester) async {
      final handle = tester.ensureSemantics();
      await show(
        tester,
        statusOf(SyncPhase.offline, waiting: 1, rejected: const [_refused]),
      );

      for (final name in [
        'Try again to save the change',
        'Discard',
        'Try again to sync',
      ]) {
        expect(find.bySemanticsLabel(name), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Try again'), findsNothing);
      handle.dispose();
    });

    testWidgets('the keyboard goes on from the pressed button', (tester) async {
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      Future<void> tabTo(String label) async {
        final center = tester.getCenter(find.text(label));
        for (var i = 0; i < 20; i++) {
          await press(LogicalKeyboardKey.tab);
          if (FocusManager.instance.primaryFocus!.rect.contains(center)) return;
        }
        fail('Tab does not lead to $label');
      }

      server.refusesChanges = true;
      await openApp(tester, server: server, url: '/account');
      await chooseFranc(tester);
      await tabTo('Try again');
      await press(LogicalKeyboardKey.enter);
      expect(server.requests, hasLength(2));

      // The card is there again, and so are its two buttons.
      await press(LogicalKeyboardKey.tab);
      await press(LogicalKeyboardKey.tab);
      await press(LogicalKeyboardKey.enter);
      expect(inCard(find.text('All changes synced')), findsOneWidget);

      // Without the buttons, the next thing is the first setting.
      await press(LogicalKeyboardKey.tab);
      await press(LogicalKeyboardKey.enter);
      expect(find.text('Deutsch'), findsOneWidget);
    });

    testWidgets('"Discard" brings back what the others see', (tester) async {
      server.refusesChanges = true;
      await openApp(tester, server: server, url: '/account');
      await chooseFranc(tester);
      expect(find.text('CHF'), findsOneWidget);
      expect(
        find.text('1\u00a0change is not saved for the others'),
        findsOneWidget,
      );

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.text('EUR (€)'), findsOneWidget);
      expect(find.text('CHF'), findsNothing);
      expect(inCard(find.text('All changes synced')), findsOneWidget);
    });

    testWidgets('"Try again" sends a refused change once more', (tester) async {
      server.refusesChanges = true;
      await openApp(tester, server: server, url: '/account');
      await chooseFranc(tester);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(
        find.text('1\u00a0change is not saved for the others'),
        findsOneWidget,
      );

      server.refusesChanges = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(inCard(find.text('All changes synced')), findsOneWidget);
      expect(find.text('CHF'), findsOneWidget);
      expect(savedProfile(server, 'fake-user'), ('Mara', 'CHF', null));
    });

    for (final (size, canSync) in [
      (_phone, false),
      (_desktop, false),
      // The sign-in is still saved, but the server does not accept it.
      (_phone, true),
      (_desktop, true),
    ]) {
      testWidgets('a lost sign-in leads to the sign-in and back, '
          '${size.width} px, saved: $canSync', (tester) async {
        final auth = FakeAuthRepository(
          const SignedIn('fake-user', canSync: true),
        );
        await openApp(
          tester,
          auth: auth,
          server: server,
          url: '/account',
          size: size,
        );
        server.problem = SyncProblem.signInAgain;
        auth.current = SignedIn('fake-user', canSync: canSync);
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(inCard(find.text('Sign in again to sync')), findsOneWidget);

        await tester.tap(find.text('Sign in again'));
        await tester.pumpAndSettle();
        expect(find.byType(EmailScreen), findsOneWidget);
        expect(currentUrl(tester), '/welcome/email?from=%2Faccount');

        await tester.enterText(find.byType(TextField), 'mara@example.com');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        server.problem = null;
        await tester.enterText(find.byType(TextField), '12345678');
        await tester.pumpAndSettle();
        expect(currentUrl(tester), '/account');
        expect(inCard(find.text('All changes synced')), findsOneWidget);
      });
    }
  });

  final everything = [
    for (final (name, phase, waiting, _, _, _, _) in _states)
      (name, statusOf(phase, waiting: waiting)),
    (
      'refused',
      statusOf(SyncPhase.offline, waiting: 1, rejected: const [_refused]),
    ),
  ];
  for (final (name, status) in everything) {
    for (final size in const [
      Size(320, 640),
      Size(640, 360),
      Size(1200, 700),
    ]) {
      testWidgets(
        '$name fits ${size.width} x ${size.height} in German with 200% text',
        (tester) async {
          // An overflow fails the test by itself.
          await show(
            tester,
            status,
            size: size,
            locale: const Locale('de'),
            textScale: 2,
          );
        },
      );
    }

    for (final brightness in Brightness.values) {
      for (final size in [_phone, _desktop]) {
        testWidgets(
          '$name is accessible at ${size.width} px, ${brightness.name}',
          (tester) async {
            final handle = tester.ensureSemantics();
            await show(tester, status, size: size, brightness: brightness);
            await expectAccessible(tester);
            handle.dispose();
          },
        );
      }
    }
  }
}
