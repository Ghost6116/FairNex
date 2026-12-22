import 'package:admin_web/core/router/app_routes.dart';
import 'package:admin_web/core/router/not_found_screen.dart';
import 'package:admin_web/features/overview/presentation/overview_screen.dart';
import 'package:admin_web/features/sign_in/presentation/sign_in_screen.dart';
import 'package:go_router/go_router.dart';

/// Creates the router of the app.
///
/// There is no sign-in and no data yet, so the overview is an empty page that anyone can open. Phase 4
/// adds the route guards, together with the server-side role checks that do the real protecting.
GoRouter createAppRouter() => GoRouter(
  initialLocation: AppRoutes.signIn,
  errorBuilder: (context, state) => const NotFoundScreen(),
  routes: [
    GoRoute(path: '/', redirect: (context, state) => AppRoutes.signIn),
    GoRoute(
      path: AppRoutes.signIn,
      builder: (context, state) => const SignInScreen(),
    ),
    GoRoute(
      path: AppRoutes.overview,
      builder: (context, state) => const OverviewScreen(),
    ),
  ],
);
