import 'dart:async';

import 'package:app_ui/app_ui.dart' show PageOrDialog;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/core/router/home_shell.dart';
import 'package:user_app/core/router/not_found_screen.dart';
import 'package:user_app/core/router/route_guard.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/account/presentation/edit_profile_screen.dart';
import 'package:user_app/features/account/presentation/licences_screen.dart';
import 'package:user_app/features/account/presentation/profile_gate.dart';
import 'package:user_app/features/account/presentation/profile_setup_screen.dart';
import 'package:user_app/features/activity/presentation/activity_screen.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/lost_sign_in.dart';
import 'package:user_app/features/auth/presentation/code_screen.dart';
import 'package:user_app/features/auth/presentation/email_screen.dart';
import 'package:user_app/features/auth/presentation/sign_in_flow.dart';
import 'package:user_app/features/auth/presentation/welcome_screen.dart';
import 'package:user_app/features/auth/presentation/welcome_shell.dart';
import 'package:user_app/features/friends/presentation/friends_screen.dart';
import 'package:user_app/features/groups/presentation/groups_screen.dart';

part 'app_router.g.dart';

/// The router of the app.
///
/// It lives as long as the app. A new one for every change of the account would lose the open page.
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final navigatorKey = GlobalKey<NavigatorState>();
  // What the browser or a link opens the app with.
  final start = Uri.parse(
    WidgetsBinding.instance.platformDispatcher.defaultRouteName,
  );
  final router = GoRouter(
    navigatorKey: navigatorKey,
    // For the first page the redirect below comes too late: go_router has already kept the damaged query.
    initialLocation: hasReadableQuery(start) ? '$start' : start.path,
    overridePlatformDefaultLocation: true,
    errorBuilder: (context, state) => const NotFoundScreen(),
    redirect: (context, state) {
      final String? target;
      if (!hasReadableQuery(state.uri)) {
        target = state.uri.path;
      } else if (state.error != null) {
        // An address that leads nowhere says so to everybody.
        target = null;
      } else {
        target = redirectFor(
          ref.read(currentAccountProvider),
          state.uri,
          setup: ref.read(profileSetupProvider),
          isSignInLost: ref.read(lostSignInProvider),
          isCodeSent: ref.read(signInFlowProvider).address != null,
        );
      }
      final navigator = navigatorKey.currentContext;
      if (target != null && navigator != null) {
        // Replaces the refused address in the history of the browser. Otherwise the back button would
        // lead to it, from there forward again, and never out of the app.
        Router.neglect(navigator, () {});
      }
      return target;
    },
    routes: [
      GoRoute(path: '/', redirect: (context, state) => AppRoutes.groups),
      ShellRoute(
        builder: (context, state, child) => WelcomeShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.welcome,
            builder: (context, state) => const WelcomeScreen(),
            routes: [
              GoRoute(
                path: 'email',
                builder: (context, state) => const EmailScreen(),
              ),
              GoRoute(
                path: 'code',
                builder: (context, state) => const CodeScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.profileSetup,
        builder: (context, state) =>
            const ProfileGate(child: ProfileSetupScreen()),
      ),
      // The branches are in the order of AppRoutes.tabs.
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            ProfileGate(child: HomeShell(shell: shell)),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.groups,
                builder: (context, state) => const GroupsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.friends,
                builder: (context, state) => const FriendsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.activity,
                builder: (context, state) => const ActivityScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.account,
                builder: (context, state) => const AccountScreen(),
                routes: [
                  GoRoute(
                    path: 'profile',
                    parentNavigatorKey: navigatorKey,
                    pageBuilder: (context, state) => PageOrDialog<void>(
                      key: state.pageKey,
                      child: const ProfileGate(child: EditProfileScreen()),
                    ),
                  ),
                  GoRoute(
                    path: 'licences',
                    builder: (context, state) => const LicencesScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  final backButton = _BrowserBackButton(router, navigatorKey);
  // Before the router does the same, so this one is asked first.
  WidgetsBinding.instance.addObserver(backButton);
  ref
    ..listen(currentAccountProvider, (before, account) {
      if (before?.userId != account.userId) {
        // What is open on a page, such as a list or a question, was meant for the person before.
        navigatorKey.currentState?.popUntil(_isPage);
      }
      final isSomebodyElse =
          before is SignedIn &&
          account is SignedIn &&
          before.userId != account.userId;
      if (isSomebodyElse) {
        // Another tab has changed the person at a moment when this one was asleep.
        router.go(AppRoutes.groups);
      } else if (account case SignedOut(endedByServer: false)) {
        // Whoever signs in next, perhaps somebody else, starts at the beginning.
        router.go(AppRoutes.welcome);
      } else {
        router.refresh();
      }
    })
    ..listen(profileSetupProvider, (_, _) => router.refresh())
    ..listen(lostSignInProvider, (_, _) => router.refresh())
    ..onDispose(() => WidgetsBinding.instance.removeObserver(backButton))
    ..onDispose(router.dispose);
  // "Back" shows the page below without asking the redirect. Whoever is signed in and only signs in again
  // goes back to their own page, not to the welcome page.
  router.routerDelegate.addListener(() {
    final location = router.routerDelegate.currentConfiguration.uri;
    if (location.path == AppRoutes.welcome &&
        ref.read(currentAccountProvider) is SignedIn) {
      scheduleMicrotask(() => router.go('$location'));
    }
  });
  return router;
}

/// Whether [route] has an address. Lists and questions that open on a page have none.
bool _isPage(Route<Object?> route) => route.settings is Page;

/// Lets "back" in a browser close what is open on a page first, as on Android. The browser only knows
/// addresses, so without this the page below would close with everything that was typed into it.
class _BrowserBackButton with WidgetsBindingObserver {
  _BrowserBackButton(this._router, this._navigatorKey);

  final GoRouter _router;
  final GlobalKey<NavigatorState> _navigatorKey;

  @override
  Future<bool> didPushRouteInformation(RouteInformation destination) async {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return false;
    var hasSomethingOpen = false;
    navigator.popUntil((route) {
      hasSomethingOpen = !_isPage(route);
      return true;
    });
    if (!hasSomethingOpen) return false;

    if (destination.state == null) {
      // Not "back" but a link that has opened the app. It leads away from this page.
      navigator.popUntil(_isPage);
      return false;
    }
    // A sign-out that is running does not let itself be closed. The page stays then too.
    await navigator.maybePop();
    // The browser has moved one step back already.
    final page = _router.routeInformationProvider.value;
    await SystemNavigator.routeInformationUpdated(
      uri: page.uri,
      state: page.state,
    );
    return true;
  }
}
