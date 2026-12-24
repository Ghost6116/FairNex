import 'package:admin_web/core/router/not_found_screen.dart';
import 'package:admin_web/features/overview/presentation/overview_screen.dart';
import 'package:admin_web/features/sign_in/presentation/sign_in_screen.dart';
import 'package:admin_web/main.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// Opens the app at [url]. 1024 px is the narrowest window the admin app has to support.
  Future<void> open(
    WidgetTester tester, {
    String url = '/',
    Size size = const Size(1024, 768),
    Locale locale = const Locale('en'),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher
      ..defaultRouteNameTestValue = url
      ..localesTestValue = [locale]
      ..textScaleFactorTestValue = textScale
      ..platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await tester.pumpWidget(const FairNexAdminApp());
    await tester.pumpAndSettle();
  }

  for (final (url, screen) in [
    ('/', SignInScreen),
    ('/sign-in', SignInScreen),
    ('/overview', OverviewScreen),
    ('/nowhere', NotFoundScreen),
  ]) {
    testWidgets('$url opens $screen', (tester) async {
      await open(tester, url: url);

      expect(find.byType(screen), findsOneWidget);
    });
  }

  testWidgets('an unknown address offers a way back', (tester) async {
    await open(tester, url: '/nowhere');

    await tester.tap(find.text('Go to sign-in'));
    await tester.pumpAndSettle();

    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('nobody can take the admin app for the user app', (tester) async {
    await open(tester);

    expect(find.byType(FairNexLogo), findsOneWidget);
    expect(find.text('FairNex'), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);
    expect(tester.widget<Title>(find.byType(Title)).title, 'FairNex Admin');
  });

  testWidgets('the sign-in page does not pretend to work', (tester) async {
    await open(tester);

    expect(
      find.text(
        'For the FairNex team only. Signing in is not possible yet. It comes with a later version.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(
      find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
      findsNothing,
    );
  });

  testWidgets('follows the dark mode of the device', (tester) async {
    await open(tester, brightness: Brightness.dark);

    expect(
      AppColors.of(tester.element(find.byType(SignInScreen))),
      AppColors.dark,
    );
  });

  // Flutter web downloads Roboto from Google when the app itself does not declare it.
  testWidgets('brings its own Roboto', (tester) async {
    expect(
      await rootBundle.loadString('FontManifest.json'),
      contains('"family":"Roboto"'),
    );
  });

  for (final (url, title) in [
    ('/sign-in', 'Sign in to FairNex Admin'),
    ('/overview', 'Overview'),
    ('/nowhere', 'Page not found'),
  ]) {
    testWidgets('$url tells screen readers its title', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, url: url);

      expect(
        find.semantics.byPredicate(
          (node) =>
              node.label == title &&
              node.flagsCollection.isHeader &&
              node.flagsCollection.namesRoute,
        ),
        findsOne,
      );
      handle.dispose();
    });
  }

  testWidgets('speaks German', (tester) async {
    await open(tester, locale: const Locale('de', 'CH'));

    expect(find.text('Bei FairNex Admin anmelden'), findsOneWidget);
  });

  testWidgets('speaks English to everyone else', (tester) async {
    await open(tester, locale: const Locale('fr'));

    expect(find.text('Sign in to FairNex Admin'), findsOneWidget);
  });

  for (final url in ['/sign-in', '/overview', '/nowhere']) {
    for (final size in const [Size(1024, 768), Size(1440, 960)]) {
      testWidgets('$url fits ${size.width} px in German with 200% text', (
        tester,
      ) async {
        // An overflow fails the test by itself.
        await open(
          tester,
          url: url,
          size: size,
          locale: const Locale('de'),
          textScale: 2,
        );
      });
    }

    for (final brightness in Brightness.values) {
      testWidgets('$url is accessible, ${brightness.name}', (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester, url: url, brightness: brightness);

        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }
  }
}
