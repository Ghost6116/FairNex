import 'package:app_ui/app_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';

import 'support/fake_auth_repository.dart';
import 'support/open_app.dart';
import 'support/pictures.dart';

/// Draws the sign-in pages with the real fonts, to compare them with M01 and W01. An overflow makes a test
/// fail by itself. The pictures are only saved on request, see [savePicture].
void main() {
  setUpAll(prepareForPictures);

  for (final (device, size) in const [
    ('phone', Size(390, 844)),
    ('tablet', Size(800, 1000)),
    ('desktop', Size(1440, 960)),
  ]) {
    for (final brightness in Brightness.values) {
      for (final language in ['en', 'de']) {
        testWidgets('$device, ${brightness.name}, $language', (tester) async {
          final auth = FakeAuthRepository();
          final suffix = '$device-${brightness.name}-$language';
          await openApp(
            tester,
            auth: auth,
            size: size,
            brightness: brightness,
            locale: Locale(language),
          );
          await savePicture(tester, 'welcome-$suffix');

          if (device != 'desktop') {
            await tester.tap(find.byIcon(AppIcons.mail));
            await tester.pumpAndSettle();
            await savePicture(tester, 'email-$suffix');
          }

          await tester.enterText(find.byType(TextField), 'mara@example.com');
          auth.failure = const SignInFailure(SignInProblem.offline);
          await tester.testTextInput.receiveAction(TextInputAction.send);
          await tester.pumpAndSettle();
          await savePicture(tester, 'email-problem-$suffix');

          auth.failure = const SignInFailure(SignInProblem.tooManyRequests);
          await tester.testTextInput.receiveAction(TextInputAction.send);
          await tester.pumpAndSettle();
          await savePicture(tester, 'email-refused-$suffix');

          auth.failure = null;
          await tester.testTextInput.receiveAction(TextInputAction.send);
          await tester.pumpAndSettle();
          await savePicture(tester, 'code-$suffix');

          auth.failure = const SignInFailure(SignInProblem.wrongOrExpiredCode);
          await tester.enterText(find.byType(TextField), '12345678');
          await tester.pumpAndSettle();
          await savePicture(tester, 'code-problem-$suffix');

          // Let the countdown end.
          await tester.pump(const Duration(minutes: 2));
          await tester.pumpAndSettle();
          await savePicture(tester, 'code-again-$suffix');
        });
      }

      testWidgets('$device, ${brightness.name}, ended session', (tester) async {
        await openApp(
          tester,
          auth: FakeAuthRepository(const SignedOut(endedByServer: true)),
          size: size,
          brightness: brightness,
        );
        await savePicture(tester, 'ended-$device-${brightness.name}');
      });
    }
  }

  testWidgets('a small phone with large text', (tester) async {
    await openApp(
      tester,
      auth: FakeAuthRepository(),
      size: const Size(320, 1000),
      locale: const Locale('de'),
      textScale: 2,
    );
    await savePicture(tester, 'large-text-welcome');
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'mara@example.com');
    await savePicture(tester, 'large-text-email');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    await savePicture(tester, 'large-text-code');
  });
}
