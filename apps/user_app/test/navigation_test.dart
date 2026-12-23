import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/router/not_found_screen.dart';
import 'package:user_app/core/router/tab_app_bar.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/activity/presentation/activity_screen.dart';
import 'package:user_app/features/friends/presentation/friends_screen.dart';
import 'package:user_app/features/groups/presentation/groups_screen.dart';

import 'support/open_app.dart';

void main() {
  String currentUrl(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .routerDelegate
          .currentConfiguration
          .uri
          .toString();

  final navigation = find.byWidgetPredicate(
    (widget) => widget is NavigationBar || widget is NavigationRail,
  );
  Finder tab(String label) =>
      find.descendant(of: navigation, matching: find.text(label));

  const tabs = [
    ('Groups', '/groups', GroupsScreen),
    ('Friends', '/friends', FriendsScreen),
    ('Activity', '/activity', ActivityScreen),
    ('Account', '/account', AccountScreen),
  ];

  testWidgets('starts at the groups', (tester) async {
    await openApp(tester);

    expect(find.byType(GroupsScreen), findsOneWidget);
    expect(currentUrl(tester), '/groups');
    expect(tester.widget<Title>(find.byType(Title)).title, 'FairNex');
  });

  testWidgets('/ leads to the groups while the app runs', (tester) async {
    await openApp(tester, url: '/account');

    GoRouter.of(tester.element(find.byType(AccountScreen))).go('/');
    await tester.pumpAndSettle();

    expect(find.byType(GroupsScreen), findsOneWidget);
    expect(currentUrl(tester), '/groups');
  });

  for (final (index, (label, url, screen)) in tabs.indexed) {
    testWidgets('$url opens the $label tab', (tester) async {
      await openApp(tester, url: url);

      expect(find.byType(screen), findsOneWidget);
      expect(currentUrl(tester), url);
      expect(find.widgetWithText(TabAppBar, label), findsOneWidget);
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.selectedIndex, index);
    });

    testWidgets('a tap on $label opens $url', (tester) async {
      // Start somewhere else, so the tap has to change the page.
      await openApp(tester, url: url == '/groups' ? '/account' : '/groups');
      expect(find.byType(screen), findsNothing);

      await tester.tap(tab(label));
      await tester.pumpAndSettle();

      expect(find.byType(screen), findsOneWidget);
      expect(currentUrl(tester), url);
    });
  }

  testWidgets('a tab stays alive while another one is open', (tester) async {
    await openApp(tester);

    await tester.tap(tab('Friends'));
    await tester.pumpAndSettle();

    expect(find.byType(GroupsScreen), findsNothing);
    expect(find.byType(GroupsScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets('tapping the open tab goes back to its first page', (
    tester,
  ) async {
    await openApp(tester, url: '/groups?x=1');

    await tester.tap(tab('Groups'));
    await tester.pumpAndSettle();

    expect(currentUrl(tester), '/groups');
  });

  testWidgets('tapping the open tab adds nothing to the browser history', (
    tester,
  ) async {
    final history = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      (call) async {
        final arguments = call.arguments;
        if (call.method == 'routeInformationUpdated' &&
            arguments is Map &&
            arguments['replace'] == false) {
          history.add(arguments['uri']);
        }
        return null;
      },
    );
    await openApp(tester);

    for (var i = 0; i < 3; i++) {
      await tester.tap(tab('Friends'));
      await tester.pumpAndSettle();
    }

    expect(history, ['/friends']);
  });

  testWidgets('the back button of Android goes to the groups, then leaves', (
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
    await openApp(tester, url: '/activity');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(GroupsScreen), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));

    await tester.binding.handlePopRoute();
    expect(calls, contains('SystemNavigator.pop'));
  });

  for (final (url, title) in [
    ('/groups', 'Groups'),
    ('/nowhere', 'Page not found'),
  ]) {
    testWidgets('screen readers get the title of $url', (tester) async {
      final handle = tester.ensureSemantics();
      await openApp(tester, url: url);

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

  testWidgets('an unknown address offers a way back', (tester) async {
    await openApp(tester, url: '/nowhere');
    expect(find.byType(NotFoundScreen), findsOneWidget);
    expect(find.text('Page not found'), findsOneWidget);

    await tester.tap(find.text('Go to Groups'));
    await tester.pumpAndSettle();

    expect(find.byType(GroupsScreen), findsOneWidget);
    expect(currentUrl(tester), '/groups');
  });

  testWidgets('the open tab survives a change of window size', (tester) async {
    await openApp(tester, size: const Size(599, 800));
    expect(find.byType(NavigationBar), findsOneWidget);
    // By tap: a start address would hide a router that starts over.
    await tester.tap(tab('Activity'));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(600, 800);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(ActivityScreen), findsOneWidget);

    tester.view.physicalSize = const Size(1200, 800);
    await tester.pumpAndSettle();
    expect(navigation, findsNothing);
    expect(find.byType(ListTile), findsNWidgets(tabs.length));
    expect(find.byType(ActivityScreen), findsOneWidget);
    expect(currentUrl(tester), '/activity');
  });

  testWidgets('the side panel shows the brand and opens tabs', (tester) async {
    await openApp(tester, size: const Size(1440, 900));
    expect(find.text('FairNex'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Friends'));
    await tester.pumpAndSettle();

    expect(find.byType(FriendsScreen), findsOneWidget);
  });

  testWidgets('speaks German', (tester) async {
    await openApp(tester, locale: const Locale('de', 'AT'));

    final labels = tester
        .widgetList<NavigationDestination>(find.byType(NavigationDestination))
        .map((destination) => destination.label);
    expect(labels, ['Gruppen', 'Freunde', 'Aktivität', 'Konto']);
  });

  testWidgets('says in German that an address leads nowhere', (tester) async {
    await openApp(tester, url: '/nowhere', locale: const Locale('de'));

    expect(find.text('Seite nicht gefunden'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Zu den Gruppen'), findsOneWidget);
  });

  testWidgets('speaks English to everyone else', (tester) async {
    await openApp(tester, locale: const Locale('fr'));

    expect(tab('Groups'), findsOneWidget);
  });

  testWidgets('follows the dark mode of the device', (tester) async {
    await openApp(tester, brightness: Brightness.dark);

    final context = tester.element(find.byType(GroupsScreen));
    expect(AppColors.of(context), AppColors.dark);
  });

  // Flutter web downloads Roboto from Google when the app itself does not declare it.
  testWidgets('brings its own Roboto', (tester) async {
    expect(
      await rootBundle.loadString('FontManifest.json'),
      contains('"family":"Roboto"'),
    );
  });

  for (final size in const [
    Size(320, 640),
    Size(640, 360),
    Size(800, 1000),
    Size(1200, 800),
  ]) {
    for (final url in ['/groups', '/nowhere']) {
      testWidgets(
        '$url fits ${size.width} x ${size.height} in German with 200% text',
        (tester) async {
          // An overflow fails the test by itself.
          await openApp(
            tester,
            url: url,
            size: size,
            locale: const Locale('de'),
            textScale: 2,
          );
        },
      );
    }
  }

  for (final brightness in Brightness.values) {
    for (final (url, width) in [
      ('/groups', 390.0),
      ('/groups', 800.0),
      ('/groups', 1440.0),
      ('/nowhere', 390.0),
    ]) {
      testWidgets('$url is accessible at $width px, ${brightness.name}', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await openApp(
          tester,
          url: url,
          size: Size(width, 800),
          brightness: brightness,
        );

        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }
  }
}
