import 'package:app_ui/app_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/account/presentation/profile_setup_screen.dart';
import 'package:user_app/features/auth/presentation/code_screen.dart';
import 'package:user_app/features/auth/presentation/email_screen.dart';
import 'package:user_app/features/auth/presentation/welcome_screen.dart';
import 'package:user_app/features/friends/presentation/friends_screen.dart';
import 'package:user_app/features/groups/presentation/groups_screen.dart';

import 'support/auth_device.dart';
import 'support/fake_auth_server.dart';
import 'support/fake_sync_server.dart';
import 'support/memory_databases.dart';
import 'support/open_app.dart';
import 'support/sync_device.dart';

/// Whole ways through the app on one device, from the first page to the sign-out. The sign-in, the sync and the
/// local database are the real ones. Only the servers are fakes, and the databases lie in the memory.
void main() {
  for (final (name, size) in const [
    ('phone', Size(390, 844)),
    ('desktop', Size(1440, 960)),
  ]) {
    void testWay(String description, Future<void> Function(_Device) body) =>
        testWidgets('$description, $name', (tester) async {
          final device = _Device(tester, size);
          await body(device);
          await device.stop();
        });

    group('a person who is new', () {
      testWay('fills in the profile once and lands on the wanted page', (
        device,
      ) async {
        await device.start('/friends');
        await device.signIn(anaEmail, from: '/friends');
        expect(find.byType(ProfileSetupScreen), findsOneWidget);
        expect(find.text(anaEmail), findsOneWidget);
        await device.fillIn('Ana Berg');

        expect(find.byType(FriendsScreen), findsOneWidget);
        expect(device.url, '/friends');
        expect(savedProfile(device.sync, ana), ('Ana Berg', 'EUR', null));

        // Neither the next start nor the next sign-in asks again.
        await device.restart('/friends');
        expect(device.url, '/friends');
        await device.signOut();
        await device.signIn(
          anaEmail,
          neverShow: find.byType(ProfileSetupScreen),
        );
        expect(find.byType(GroupsScreen), findsOneWidget);
      });

      testWay('can leave the form and start again', (device) async {
        await device.start('/');
        await device.signIn(anaEmail);
        await device.tester.enterText(find.byType(TextField), 'Ana');
        await device.tester.pumpAndSettle();
        await device.tap(find.text('Sign out'));
        await device.answerDialog('Sign out');
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(device.databases.hasDataOf(ana), isFalse);

        await device.signIn(anaEmail);
        expect(find.byType(ProfileSetupScreen), findsOneWidget);
        expect(find.text('Ana'), findsNothing);
      });
    });

    testWay('a person with a profile never sees the form', (device) async {
      device.sync.setUpProfile(ana, name: 'Ana Berg');
      await device.start('/friends');
      await device.signIn(
        anaEmail,
        from: '/friends',
        neverShow: find.byType(ProfileSetupScreen),
      );
      expect(find.byType(FriendsScreen), findsOneWidget);

      await device.restart('/account');
      expect(find.byType(AccountScreen), findsOneWidget);
      expect(find.text('Ana Berg'), findsWidgets);
      expect(find.text(anaEmail), findsWidgets);
    });

    group('a sign-out', () {
      Future<void> startAsAna(_Device device) async {
        device.sync.setUpProfile(ana, name: 'Ana Berg');
        await device.start('/');
        await device.signIn(anaEmail);
        expect(device.databases.hasDataOf(ana), isTrue);
      }

      void expectSignedOut(_Device device) {
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(device.url, '/welcome');
        expect(find.textContaining('Ana'), findsNothing);
        expect(device.databases.hasDataOf(ana), isFalse);
        expect(device.auth.savedSession, isNull);
      }

      testWay('with nothing left deletes the data here and keeps it in the '
          'account', (device) async {
        await startAsAna(device);
        await device.chooseFranc();
        await device.signOut();

        expectSignedOut(device);
        expect(device.logoutScopes, ['local']);
        expect(savedProfile(device.sync, ana), ('Ana Berg', 'CHF', null));
        await device.signIn(anaEmail);
        await device.openAccount();
        expect(find.text('CHF'), findsOneWidget);
      });

      testWay('with changes left says so, and loses them only on request', (
        device,
      ) async {
        await startAsAna(device);
        device.sync.refusesChanges = true;
        await device.chooseFranc();

        await device.askToSignOut();
        expect(
          find.textContaining('The server did not accept 1\u00a0change.'),
          findsOneWidget,
        );
        await device.answerDialog('Stay signed in');
        expect(find.byType(AccountScreen), findsOneWidget);
        expect(find.text('CHF'), findsOneWidget);
        expect(device.databases.hasDataOf(ana), isTrue);

        await device.askToSignOut();
        await device.answerDialog('Sign out anyway');
        expectSignedOut(device);

        device.sync.refusesChanges = false;
        await device.signIn(anaEmail);
        await device.openAccount();
        expect(find.text('EUR (€)'), findsOneWidget);
        expect(find.text('CHF'), findsNothing);
      });

      testWay('works offline', (device) async {
        await startAsAna(device);
        device.beOffline();
        await device.chooseFranc();

        await device.askToSignOut();
        expect(
          find.textContaining('1\u00a0change is not in your account yet.'),
          findsOneWidget,
        );
        await device.answerDialog('Sign out anyway');
        expectSignedOut(device);

        // The next start does not know the person either.
        await device.restart('/account');
        expect(find.byType(WelcomeScreen), findsOneWidget);
      });

      testWay('on all devices ends every session', (device) async {
        await startAsAna(device);
        await device.askToSignOut(row: 'Sign out on all devices');
        await device.answerDialog('Sign out');

        expectSignedOut(device);
        expect(device.logoutScopes.first, 'global');
        expect(
          find.text('Your other devices are still signed in'),
          findsNothing,
        );
      });

      testWay('on all devices says offline that the others stay signed in', (
        device,
      ) async {
        await startAsAna(device);
        device.beOffline();
        await device.askToSignOut(row: 'Sign out on all devices');
        await device.answerDialog('Sign out');

        expectSignedOut(device);
        expect(
          find.text('Your other devices are still signed in'),
          findsOneWidget,
        );
      });
    });

    group('the next person sees nothing of the first', () {
      testWay('when they are new', (device) async {
        await device.start('/friends');
        await device.signIn(anaEmail, from: '/friends');
        await device.fillIn('Ana Berg');
        await device.chooseFranc();
        await device.signOut();

        await device.signIn(benEmail, neverShow: find.textContaining('Ana'));
        expect(find.byType(ProfileSetupScreen), findsOneWidget);
        expect(find.text(benEmail), findsOneWidget);
        expect(find.text('EUR · Euro (€)'), findsOneWidget);
        await device.fillIn('Ben Cole');

        // They start at the beginning, not where Ana was.
        expect(device.url, '/groups');
        await device.openAccount();
        expect(find.text('Ben Cole'), findsWidgets);
        expect(find.text('EUR (€)'), findsOneWidget);
        expect(find.textContaining('Ana'), findsNothing);
        expect(savedProfile(device.sync, ana), ('Ana Berg', 'CHF', null));
        expect(savedProfile(device.sync, ben), ('Ben Cole', 'EUR', null));
      });

      testWay('when they have a profile and the first one lost changes', (
        device,
      ) async {
        device.sync
          ..setUpProfile(ana, name: 'Ana Berg')
          ..setUpProfile(ben, name: 'Ben Cole');
        await device.start('/');
        await device.signIn(anaEmail);
        device.sync.problem = SyncProblem.later;
        await device.chooseFranc();
        await device.askToSignOut();
        await device.answerDialog('Sign out anyway');
        device.sync.problem = null;

        await device.signIn(
          benEmail,
          neverShow: find.byWidgetPredicate(
            (widget) =>
                widget is ProfileSetupScreen ||
                widget is Text && (widget.data ?? '').contains('Ana'),
          ),
        );
        await device.openAccount();
        expect(find.text('Ben Cole'), findsWidgets);
        expect(find.text('All changes synced'), findsWidgets);
        // What Ana could not send does not go to anybody.
        expect(savedProfile(device.sync, ana), ('Ana Berg', 'EUR', null));
        expect(savedProfile(device.sync, ben), ('Ben Cole', 'EUR', null));
      });
    });
  }
}

/// A phone or a computer with the app, and somebody who uses it.
class _Device {
  _Device(this.tester, this._size) {
    auth.onEmpty = databases.delete;
  }

  final WidgetTester tester;
  final Size _size;

  final auth = AuthDevice();
  final sync = FakeSyncServer();
  final databases = KeptDatabases();
  final _preferences = <String, String>{};

  String get url => currentUrl(tester);

  /// Which sessions the server was asked to end, in order.
  List<String?> get logoutScopes => [
    for (final request in auth.server.requestsTo('logout'))
      request.url.queryParameters['scope'],
  ];

  /// Opens the app at [url].
  Future<void> start(String url) async => openApp(
    tester,
    auth: await auth.start(),
    server: sync,
    databases: databases,
    preferences: _preferences,
    url: url,
    size: _size,
    locale: const Locale('en', 'DE'),
  );

  /// Closes the app.
  Future<void> stop() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    auth.stop();
  }

  Future<void> restart(String url) async {
    await stop();
    await start(url);
  }

  void beOffline() {
    auth.server.isOffline = true;
    sync.problem = SyncProblem.offline;
  }

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Signs in with a code from the welcome page. [neverShow] must not be there in any frame after the code.
  Future<void> signIn(String email, {String? from, Finder? neverShow}) async {
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(
      url,
      '${Uri(path: '/welcome', queryParameters: from == null ? null : {'from': from})}',
    );
    if (find.byType(EmailScreen).evaluate().isEmpty) {
      await tap(find.text('Continue with email'));
    }
    await tester.enterText(find.byType(TextField), email);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.byType(CodeScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField), '12345678');
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (neverShow != null) expect(neverShow, findsNothing);
    }
    await tester.pumpAndSettle();
    expect(find.byType(CodeScreen), findsNothing);
  }

  /// Fills in the profile of somebody who is new.
  Future<void> fillIn(String name) async {
    await tester.enterText(find.byType(TextField), name);
    FocusManager.instance.primaryFocus!.unfocus();
    await tap(find.byType(ProgressButton));
  }

  Future<void> openAccount() async {
    if (find.byType(AccountScreen).evaluate().isEmpty) {
      await tap(find.text('Account'));
    }
  }

  /// Makes the Swiss franc the default currency.
  Future<void> chooseFranc() async {
    await openAccount();
    await tap(find.text('Default currency'));
    await tester.enterText(find.byType(TextField), 'chf');
    await tester.pumpAndSettle();
    await tap(find.text('CHF · Swiss Franc'));
  }

  Future<void> askToSignOut({String row = 'Sign out'}) async {
    await openAccount();
    await tap(find.text(row));
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  Future<void> answerDialog(String answer) async {
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, answer),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> signOut() async {
    await askToSignOut();
    await answerDialog('Sign out');
  }
}
