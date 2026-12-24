import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/account/presentation/edit_profile_screen.dart';
import 'package:user_app/features/account/presentation/profile_setup_screen.dart';
import 'package:user_app/features/auth/domain/account_state.dart';

import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/memory_databases.dart';
import 'support/open_app.dart';
import 'support/sync_device.dart';

const _ana = SignedIn('ana-id', canSync: true);
const _ben = SignedIn('ben-id', canSync: true);

/// All tabs of a browser share the sign-in. A tab in the background draws nothing, so for it Ana can become
/// Ben in one moment. Nothing that she has opened or typed may count for him.
void main() {
  late FakeSyncServer server;
  late FakeAuthRepository auth;
  late KeptDatabases databases;

  setUp(() {
    server = FakeSyncServer()
      ..setUpProfile('ana-id', name: 'Ana Berg')
      ..setUpProfile('ben-id', name: 'Ben Cole');
    auth = FakeAuthRepository(_ana);
    databases = KeptDatabases();
  });

  Future<void> open(
    WidgetTester tester,
    String url, {
    required Size size,
    FakeAuthRepository? as,
  }) => openApp(
    tester,
    auth: as ?? auth,
    server: server,
    databases: databases,
    url: url,
    size: size,
    locale: const Locale('en', 'DE'),
  );

  /// The other tab of Ben has loaded his profile already. So this one knows it at once.
  Future<void> loadBen(WidgetTester tester, Size size) async {
    await open(tester, '/groups', size: size, as: FakeAuthRepository(_ben));
    await tester.pumpWidget(const SizedBox());
  }

  /// Ben takes the place of Ana while this tab draws nothing.
  Future<void> changePerson(
    WidgetTester tester, {
    required bool isSignOutSeen,
  }) async {
    if (isSignOutSeen) auth.current = const SignedOut();
    auth.current = _ben;
    await tester.binding.delayed(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(390, 844), Size(1440, 960)]) {
    for (final isSignOutSeen in [false, true]) {
      final how =
          '${isSignOutSeen ? 'after a sign-out' : 'at once'}, '
          '${size.width} px';

      testWidgets('the form with the name of Ana closes: $how', (tester) async {
        await loadBen(tester, size);
        await open(tester, '/account/profile', size: size);
        await tester.enterText(find.byType(TextField), 'Ana Secret');
        await tester.pumpAndSettle();

        await changePerson(tester, isSignOutSeen: isSignOutSeen);

        expect(find.byType(EditProfileScreen), findsNothing);
        expect(currentUrl(tester), '/groups');
        // The tab for the account does not remember her either.
        await tap(tester, find.text('Account'));
        expect(currentUrl(tester), '/account');
        expect(find.text('Ben Cole'), findsWidgets);
        expect(find.textContaining('Ana'), findsNothing);
        expect(savedProfile(server, 'ben-id'), ('Ben Cole', 'EUR', null));
      });

      testWidgets('the tabs start from the beginning: $how', (tester) async {
        await loadBen(tester, size);
        await open(tester, '/account', size: size);
        await tap(tester, find.text('Open-source licences'));
        expect(currentUrl(tester), '/account/licences');

        await changePerson(tester, isSignOutSeen: isSignOutSeen);
        expect(currentUrl(tester), '/groups');
        await tap(tester, find.text('Account'));

        expect(currentUrl(tester), '/account');
        expect(find.byType(AccountScreen), findsOneWidget);
      });

      testWidgets('the setup form is empty for the next one: $how', (
        tester,
      ) async {
        server = FakeSyncServer();
        await loadBen(tester, size);
        await open(tester, '/friends', size: size);
        await tester.enterText(find.byType(TextField), 'Ana Secret');
        await tap(tester, find.widgetWithText(SelectField, 'Default currency'));
        await tap(tester, find.text('ALL · Albanian Lek'));

        await changePerson(tester, isSignOutSeen: isSignOutSeen);

        expect(find.byType(ProfileSetupScreen), findsOneWidget);
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.controller!.text, isEmpty);
        expect(find.text('EUR · Euro (€)'), findsOneWidget);
        // Nor does it lead to the page that Ana wanted.
        expect(currentUrl(tester), '/profile-setup');
      });

      testWidgets('an open list closes: $how', (tester) async {
        await loadBen(tester, size);
        await open(tester, '/account', size: size);
        await tap(tester, find.text('Default currency'));
        expect(find.text('ALL · Albanian Lek'), findsOneWidget);

        await changePerson(tester, isSignOutSeen: isSignOutSeen);

        expect(find.text('ALL · Albanian Lek'), findsNothing);
        expect(currentUrl(tester), '/groups');
      });

      testWidgets('the question of a sign-out closes: $how', (tester) async {
        await loadBen(tester, size);
        await open(tester, '/account', size: size);
        await tap(tester, find.text('Sign out'));
        expect(find.byType(AlertDialog), findsOneWidget);

        await changePerson(tester, isSignOutSeen: isSignOutSeen);

        expect(find.byType(AlertDialog), findsNothing);
        expect(auth.calls, isEmpty);
        expect(auth.current, _ben);
        // Ben gets a question of his own.
        await tap(tester, find.text('Account'));
        await tap(tester, find.text('Sign out'));
        expect(find.byType(AlertDialog), findsOneWidget);
      });
    }

    testWidgets(
      'a tap on "Sign out" that comes just after the change counts for '
      'nobody, ${size.width} px',
      (tester) async {
        await loadBen(tester, size);
        await open(tester, '/account', size: size);
        await tap(tester, find.text('Sign out'));
        final button = tester.getCenter(
          find.widgetWithText(FilledButton, 'Sign out'),
        );

        auth.current = _ben;
        await tester.binding.delayed(Duration.zero);
        // The picture of the question is still there.
        await tester.tapAt(button);
        await tester.pumpAndSettle();

        expect(auth.calls, isEmpty);
        expect(auth.current, _ben);
        expect(databases.hasDataOf('ben-id'), isTrue);
      },
    );

    testWidgets(
      'Ben can sign out while the sign-out of Ana still waits for the '
      'server, ${size.width} px',
      (tester) async {
        await loadBen(tester, size);
        await open(tester, '/account', size: size);
        await tap(tester, find.text('Sign out on all devices'));
        final answer = Completer<void>();
        auth.answer = answer.future;
        await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(currentUrl(tester), '/welcome');

        auth.current = _ben;
        await tester.pumpAndSettle();
        await tap(tester, find.text('Account'));
        await tap(tester, find.text('Sign out'));

        expect(find.text('Sign out?'), findsOneWidget);
        answer.complete();
        await tester.pumpAndSettle();
        // The answer for Ana does not close it.
        expect(find.text('Sign out?'), findsOneWidget);
      },
    );
  }

  testWidgets('the same person keeps the page after a new sign-in', (
    tester,
  ) async {
    await open(tester, '/account/profile', size: const Size(390, 844));
    await tester.enterText(find.byType(TextField), 'Ana Silva');

    for (final canSync in [false, true]) {
      auth.current = SignedIn('ana-id', canSync: canSync);
      await tester.pumpAndSettle();
      expect(find.text('Ana Silva'), findsOneWidget);
    }
    expect(
      GoRouter.of(tester.element(find.byType(EditProfileScreen))).state.uri,
      Uri.parse('/account/profile'),
    );
  });
}
