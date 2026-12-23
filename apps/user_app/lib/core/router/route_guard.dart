import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/features/auth/domain/account_state.dart';

/// Where to go instead of [location], or null when [account] may see it.
///
/// The page that somebody wanted before the sign-in stays in the address, as `from`. So it also survives
/// a reload in the browser. The email address does not, so without [isCodeSent] nobody knows where the
/// code went, and the sign-in starts again at the email step.
String? redirectFor(
  AccountState account,
  Uri location, {
  required bool isCodeSent,
}) {
  final isWelcome = _isWelcome(location);
  return switch (account) {
    SignedOut() when !isWelcome => _welcomeOnTheWayTo(location),
    SignedOut() when !isCodeSent && location.path == AppRoutes.welcomeCode =>
      '${location.replace(path: AppRoutes.welcomeEmail)}',
    SignedIn() when isWelcome => _wantedPage(location),
    _ => null,
  };
}

/// Whether the query of [location] can be read. In a damaged link such as `?x=%FF` it cannot, and go_router
/// fails when it opens the page.
bool hasReadableQuery(Uri location) {
  try {
    location.queryParameters;
    return true;
  } on FormatException {
    return false;
  }
}

bool _isWelcome(Uri location) =>
    location.path == AppRoutes.welcome ||
    location.path.startsWith('${AppRoutes.welcome}/');

String _welcomeOnTheWayTo(Uri location) {
  // The page that opens anyway needs no note.
  if (const ['/', AppRoutes.groups].contains('$location')) {
    return AppRoutes.welcome;
  }
  final wanted = Uri(
    path: location.path,
    query: location.hasQuery ? location.query : null,
  );
  return '${Uri(path: AppRoutes.welcome, queryParameters: {'from': '$wanted'})}';
}

String _wantedPage(Uri location) {
  final from = Uri.tryParse(location.queryParameters['from'] ?? '');
  // Anybody can write a link with a `from`. It must not lead out of the app, like `//example.com`.
  final isInApp =
      from != null &&
      !from.hasScheme &&
      !from.hasAuthority &&
      from.path.startsWith('/') &&
      !from.path.startsWith('//') &&
      !_isWelcome(from);
  return isInApp ? '$from' : AppRoutes.groups;
}
