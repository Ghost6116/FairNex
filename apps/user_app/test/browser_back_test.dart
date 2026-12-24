import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/account/presentation/edit_profile_screen.dart';
import 'package:user_app/features/account/presentation/profile_setup_screen.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/groups/presentation/groups_screen.dart';

import 'support/fake_auth_repository.dart';
import 'support/fake_browser.dart';
import 'support/fake_sync_server.dart';
import 'support/open_app.dart';

/// Lists and questions have no address, but "back" in a browser closes them all the same, and nothing else.
void main() {
  late FakeSyncServer server;
  late FakeAuthRepository auth;

  setUp(() {
    server = FakeSyncServer()..setUpProfile('fake-user');
    auth = FakeAuthRepository(const SignedIn('fake-user', canSync: true));
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final list = find.text('ALL · Albanian Lek');
  final currency = find.widgetWithText(SelectField, 'Default currency');

  for (final size in const [Size(390, 844), Size(1440, 960)]) {
    Future<FakeBrowser> open(WidgetTester tester, String url) async {
      final browser = FakeBrowser(tester, url);
      await openApp(
        tester,
        auth: auth,
        server: server,
        url: url,
        size: size,
        locale: const Locale('en', 'DE'),
      );
      return browser;
    }

    testWidgets('a list in the form for the profile, ${size.width} px', (
      tester,
    ) async {
      final browser = await open(tester, '/groups');
      await tap(tester, find.text('Account'));
      await tap(
        tester,
        size.width < 600
            ? find.byTooltip('Edit profile')
            : find.text('Edit profile'),
      );
      await tester.enterText(find.byType(TextField), 'Mara Weiß');
      const history = ['/groups', '/account', '/account/profile'];

      // As often as somebody likes.
      for (var i = 0; i < 2; i++) {
        await tap(tester, currency);
        expect(list, findsOneWidget);
        expect(browser.history, history);
        await browser.back();

        expect(list, findsNothing);
        expect(find.byType(EditProfileScreen), findsOneWidget);
        expect(find.text('Mara Weiß'), findsOneWidget);
        expect(currentUrl(tester), '/account/profile');
        expect(browser.history, history);
      }

      // Without a list it closes the form.
      await browser.back();
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(currentUrl(tester), '/account');
      await browser.back();
      expect(find.byType(GroupsScreen), findsOneWidget);
      await browser.back();
      expect(browser.hasLeft, isTrue);
    });

    testWidgets('a list on the Account page, ${size.width} px', (tester) async {
      final browser = await open(tester, '/groups');
      await tap(tester, find.text('Account'));
      await tap(tester, find.text('Default currency'));
      await browser.back();

      expect(list, findsNothing);
      expect(find.byType(AccountScreen), findsOneWidget);
      expect(browser.history, ['/groups', '/account']);
    });

    testWidgets('a list in the form for somebody new, ${size.width} px', (
      tester,
    ) async {
      server = FakeSyncServer();
      auth = FakeAuthRepository();
      final browser = await open(tester, '/groups');
      if (size.width < 1200) await tap(tester, find.byType(FilledButton));
      await tester.enterText(find.byType(TextField), 'mara@example.com');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '12345678');
      await tester.pumpAndSettle();
      expect(find.byType(ProfileSetupScreen), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Mara');
      await tap(tester, currency);
      await browser.back();

      expect(list, findsNothing);
      expect(find.byType(ProfileSetupScreen), findsOneWidget);
      expect(find.text('Mara'), findsOneWidget);
      expect(browser.hasLeft, isFalse);
    });

    testWidgets('the question of a sign-out, but not while it works, '
        '${size.width} px', (tester) async {
      final browser = await open(tester, '/groups');
      await tap(tester, find.text('Account'));
      await tap(tester, find.text('Sign out'));
      await browser.back();
      expect(find.byType(AlertDialog), findsNothing);
      expect(auth.calls, isEmpty);
      expect(currentUrl(tester), '/account');

      await tap(tester, find.text('Sign out'));
      final answer = Completer<void>();
      auth.answer = answer.future;
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pump();
      await browser.back(settles: false);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(browser.history, ['/groups', '/account']);

      answer.complete();
      await tester.pumpAndSettle();
      expect(currentUrl(tester), '/welcome');
    });
  }

  testWidgets('a link closes the list and opens its page', (tester) async {
    await openApp(tester, auth: auth, server: server, url: '/account');
    await tap(tester, find.text('Default currency'));
    expect(list, findsOneWidget);

    unawaited(tester.binding.handlePushRoute('/groups'));
    await tester.pumpAndSettle();

    expect(list, findsNothing);
    expect(currentUrl(tester), '/groups');
  });
}
