import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/features/account/domain/profile.dart';
import 'package:user_app/features/auth/domain/account_state.dart';

/// Where to go instead of [location], or null when [account] may see it.
///
/// The page that somebody wanted before the sign-in stays in the address, as `from`. So it also survives
/// a reload in the browser. The email address does not, so without [isCodeSent] nobody knows where the
/// code went, and the sign-in starts again at the email step.
///
/// With [isSignInLost], somebody who is signed in may see the steps of the sign-in too.
///
/// As long as [setup] is unknown, nobody is sent to the profile or away from it: a `ProfileGate` covers
/// the page meanwhile.
String? redirectFor(
  AccountState account,
  Uri location, {
  required ProfileSetup setup,
  required bool isSignInLost,
  required bool isCodeSent,
}) {
  final isWelcome = _isIn(AppRoutes.welcome, location);
  final isStep = isWelcome && location.path != AppRoutes.welcome;
  final maySignIn = switch (account) {
    SignedOut() => isWelcome,
    // Their data stays open while they sign in again.
    SignedIn() => isStep && isSignInLost,
  };
  if (maySignIn) {
    return !isCodeSent && location.path == AppRoutes.welcomeCode
        ? '${location.replace(path: AppRoutes.welcomeEmail)}'
        : null;
  }
  if (account is SignedOut) return onTheWayTo(AppRoutes.welcome, location);

  final isSetup = _isIn(AppRoutes.profileSetup, location);
  return switch (setup) {
    ProfileSetup.missing when !isSetup => onTheWayTo(
      AppRoutes.profileSetup,
      location,
    ),
    ProfileSetup.unknown when isWelcome => _wantedPage(location),
    ProfileSetup.done when isWelcome || isSetup => _wantedPage(location),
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

/// The address of [stop], a page that leads back to [location] when the person is done there. When
/// [location] is such a page itself, that is the one it leads to.
String onTheWayTo(String stop, Uri location) {
  final wanted = _isStop(location)
      ? _wantedPage(location)
      : '${Uri(path: location.path, query: location.hasQuery ? location.query : null)}';
  // The page that opens anyway needs no note.
  if (const ['/', AppRoutes.groups].contains(wanted)) return stop;
  return '${Uri(path: stop, queryParameters: {'from': wanted})}';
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
      !_isStop(from);
  return isInApp ? '$from' : AppRoutes.groups;
}

bool _isStop(Uri location) =>
    _isIn(AppRoutes.welcome, location) ||
    _isIn(AppRoutes.profileSetup, location);

bool _isIn(String page, Uri location) =>
    location.path == page || location.path.startsWith('$page/');
