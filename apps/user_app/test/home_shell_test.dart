import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/core/router/home_shell.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

import 'support/fake_auth_repository.dart';
import 'support/open_app.dart';

void main() {
  final bar = find.byType(NavigationBar);

  // Without help from AppScaffold, nobody gets out of a page that has nothing to press.
  for (final width in [390.0, 800.0, 1440.0]) {
    for (final url in AppRoutes.tabs) {
      testWidgets('the Tab key leads from $url to another tab, $width px', (
        tester,
      ) async {
        await openApp(tester, url: url, size: Size(width, 800));
        final (label, target) = url == AppRoutes.friends
            ? ('Activity', AppRoutes.activity)
            : ('Friends', AppRoutes.friends);

        bool isOnTarget() => FocusManager.instance.primaryFocus!.rect.contains(
          tester.getCenter(find.text(label).last),
        );
        // More presses than any of these pages needs.
        for (var i = 0; i < 20; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          if (FocusManager.instance.primaryFocus is! FocusScopeNode &&
              isOnTarget()) {
            break;
          }
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(currentUrl(tester), target);
      });
    }
  }

  group('pages below a tab', () {
    /// The shell with two pages below Friends: one inside of the tab, and a form over everything.
    Future<GoRouter> open(
      WidgetTester tester,
      String url, {
      double width = 390,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      final root = GlobalKey<NavigatorState>();
      Widget page(String text) => Scaffold(appBar: AppBar(title: Text(text)));
      final router = GoRouter(
        navigatorKey: root,
        initialLocation: url,
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, shell) => HomeShell(shell: shell),
            branches: [
              for (final tab in AppRoutes.tabs)
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: tab,
                      builder: (context, state) => page('First $tab'),
                      routes: [
                        if (tab == AppRoutes.friends) ...[
                          GoRoute(
                            path: 'form',
                            parentNavigatorKey: root,
                            pageBuilder: (context, state) => PageOrDialog<void>(
                              key: state.pageKey,
                              child: const PageOrDialogFrame(
                                title: 'Form',
                                child: SizedBox(),
                              ),
                            ),
                          ),
                          GoRoute(
                            path: ':id',
                            builder: (context, state) => page('Detail'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          // Nobody is signed in, so the side panel needs no data.
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return router;
    }

    String urlOf(GoRouter router) =>
        '${router.routerDelegate.currentConfiguration.uri}';

    testWidgets('have the whole window on a phone', (tester) async {
      final router = await open(tester, '/friends');
      expect(bar, findsOneWidget);

      router.go('/friends/7');
      await tester.pumpAndSettle();
      expect(find.text('Detail'), findsOneWidget);
      expect(bar, findsNothing);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('First /friends'), findsOneWidget);
      expect(bar, findsOneWidget);

      // Opened on top, without a new address.
      unawaited(router.push('/friends/7'));
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
    });

    testWidgets('leave the rail and the side panel where they are', (
      tester,
    ) async {
      final router = await open(tester, '/friends/7', width: 800);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('Detail'), findsOneWidget);

      tester.view.physicalSize = const Size(1440, 800);
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNWidgets(AppRoutes.tabs.length));

      // The open tab leads back to its first page.
      await tester.tap(find.widgetWithText(ListTile, 'Friends'));
      await tester.pumpAndSettle();
      expect(urlOf(router), '/friends');
      expect(find.text('Detail'), findsNothing);
    });

    testWidgets('a form covers the bar, which stays below it', (tester) async {
      final router = await open(tester, '/friends/form');
      expect(bar, findsNothing);
      // Still there, so it does not disappear while the form slides in.
      expect(find.byType(NavigationBar, skipOffstage: false), findsOneWidget);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(urlOf(router), '/friends');
      expect(bar, findsOneWidget);
    });

    testWidgets('a form is a dialog over the page from 600 px', (tester) async {
      final router = await open(tester, '/friends/form', width: 600);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('First /friends'), findsOneWidget);
      expect(find.byType(NavigationRail), findsOneWidget);

      // Next to the dialog: nothing that was typed may get lost.
      await tester.tapAt(const Offset(5, 795));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(urlOf(router), '/friends');
    });

    for (final page in ['7', 'form']) {
      testWidgets('back from $page: first page, first tab, out of the app', (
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
        final router = await open(tester, '/friends/$page');

        for (final url in ['/friends', '/groups']) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(urlOf(router), url);
          expect(calls, isNot(contains('SystemNavigator.pop')));
        }
        await tester.binding.handlePopRoute();
        expect(calls, contains('SystemNavigator.pop'));
      });
    }

    testWidgets('a tab remembers its page while another one is open', (
      tester,
    ) async {
      final router = await open(tester, '/friends/7', width: 800);

      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      expect(urlOf(router), '/activity');
      await tester.tap(find.text('Friends'));
      await tester.pumpAndSettle();
      expect(urlOf(router), '/friends/7');
    });
  });
}
