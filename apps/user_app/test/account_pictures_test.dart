import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/auth/domain/account_state.dart';

import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/open_app.dart';
import 'support/pictures.dart';

/// Draws the profile and Account pages with the real fonts, to compare them with M02, W02, M14, W13 and W03.
/// The pictures are only saved on request, see [savePicture].
void main() {
  setUpAll(() async {
    await prepareForPictures();
    LicenseRegistry.addLicense(
      () => Stream.fromIterable(const [
        LicenseEntryWithLineBreaks([
          'drift',
          'sqlite3',
        ], 'MIT License\n\nText.'),
        LicenseEntryWithLineBreaks(['go_router'], 'BSD License\n\nText.'),
      ]),
    );
  });

  for (final (device, size, brightness, language, textScale) in const [
    ('phone', Size(390, 844), Brightness.light, 'en', 1.0),
    ('phone', Size(390, 844), Brightness.dark, 'de', 1.0),
    ('tablet', Size(800, 1100), Brightness.light, 'en', 1.0),
    ('desktop', Size(1440, 960), Brightness.light, 'en', 1.0),
    ('desktop', Size(1440, 960), Brightness.dark, 'de', 1.0),
    ('small', Size(320, 640), Brightness.light, 'de', 2.0),
  ]) {
    final suffix = '$device-${brightness.name}-$language';

    Future<FakeAuthRepository> open(
      WidgetTester tester,
      String url,
      FakeSyncServer server,
    ) async {
      final auth = FakeAuthRepository(const SignedIn('user-1', canSync: true))
        ..email = 'ansh@example.com';
      await openApp(
        tester,
        auth: auth,
        server: server,
        url: url,
        size: size,
        brightness: brightness,
        locale: Locale(language, 'DE'),
        textScale: textScale,
      );
      return auth;
    }

    FakeSyncServer known() =>
        FakeSyncServer()..setUpProfile('user-1', name: 'Ansh Kumar');

    testWidgets('profile setup, $suffix', (tester) async {
      await open(tester, '/groups', FakeSyncServer());
      await tester.enterText(find.byType(TextField), 'Ansh Kumar');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      await savePicture(tester, 'setup-$suffix');

      await tester.enterText(find.byType(TextField), '');
      // Otherwise the page scrolls back to the field.
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      final button = find.byType(FilledButton);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      await savePicture(tester, 'setup-error-$suffix');
    });

    testWidgets('edit profile and the lists, $suffix', (tester) async {
      await open(tester, '/account/profile', known());
      await savePicture(tester, 'edit-$suffix');

      final currency = find.textContaining('EUR ·');
      await tester.ensureVisible(currency);
      await tester.pumpAndSettle();
      await tester.tap(currency);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'dollar');
      await tester.pumpAndSettle();
      await savePicture(tester, 'currencies-$suffix');
    });

    testWidgets('Account, $suffix', (tester) async {
      final server = known();
      await open(tester, '/account', server);
      await savePicture(tester, 'account-$suffix');

      final signOut = find.text(language == 'de' ? 'Abmelden' : 'Sign out');
      await tester.ensureVisible(signOut);
      await tester.pumpAndSettle();
      await savePicture(tester, 'account-end-$suffix');
      await tester.tap(signOut);
      await tester.pumpAndSettle();
      await savePicture(tester, 'sign-out-$suffix');
    });

    testWidgets('Account in every other state, $suffix', (tester) async {
      for (final problem in [
        SyncProblem.offline,
        SyncProblem.later,
        SyncProblem.signInAgain,
        SyncProblem.accountDisabled,
      ]) {
        final server = known();
        await open(tester, '/account', server);
        server.problem = problem;
        final row = find.text(language == 'de' ? 'Sprache' : 'Language');
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(language == 'de' ? 'Deutsch' : 'English').last,
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await savePicture(tester, 'account-${problem.name}-$suffix');

        if (problem == SyncProblem.offline) {
          final signOut = find.text(
            language == 'de'
                ? 'Auf allen Geräten abmelden'
                : 'Sign out on all devices',
          );
          await tester.ensureVisible(signOut);
          await tester.pumpAndSettle();
          await tester.tap(signOut);
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          await savePicture(tester, 'sign-out-changes-$suffix');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the licences, $suffix', (tester) async {
      await open(tester, '/account/licences', known());
      await savePicture(tester, 'licences-$suffix');
      await tester.tap(find.text('drift'));
      await tester.pumpAndSettle();
      await savePicture(tester, 'licence-$suffix');
    });
  }
}
