import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/core/router/home_shell.dart';
import 'package:user_app/core/router/not_found_screen.dart';
import 'package:user_app/core/router/route_guard.dart';
import 'package:user_app/features/account/presentation/account_screen.dart';
import 'package:user_app/features/activity/presentation/activity_screen.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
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
      // The branches are in the order of AppRoutes.tabs.
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(shell: shell),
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
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref
    ..listen(currentAccountProvider, (_, account) {
      if (account case SignedOut(endedByServer: false)) {
        // Whoever signs in next, perhaps somebody else, starts at the beginning.
        router.go(AppRoutes.welcome);
      } else {
        router.refresh();
      }
    })
    ..onDispose(router.dispose);
  return router;
}
