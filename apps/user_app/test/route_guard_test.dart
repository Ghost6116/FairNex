import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/router/route_guard.dart';
import 'package:user_app/features/account/domain/profile.dart';
import 'package:user_app/features/auth/domain/account_state.dart';

void main() {
  for (final (location, target) in const [
    ('/', '/welcome'),
    ('/groups', '/welcome'),
    ('/friends', '/welcome?from=%2Ffriends'),
    ('/groups?x=1&y=2', '/welcome?from=%2Fgroups%3Fx%3D1%26y%3D2'),
    // Android hands over the whole address of a link.
    ('https://app.example.com/friends', '/welcome?from=%2Ffriends'),
    ('/welcomes', '/welcome?from=%2Fwelcomes'),
    ('/welcome', null),
    ('/welcome/email', null),
    ('/welcome/code?from=%2Ffriends', null),
    // The page behind the profile is the wanted one.
    ('/profile-setup', '/welcome'),
    ('/profile-setup?from=%2Ffriends', '/welcome?from=%2Ffriends'),
    ('/profile-setup?from=%2F%2Fexample.com', '/welcome'),
  ]) {
    for (final ended in [true, false]) {
      test('signed out${ended ? ' by the server' : ''}, at $location goes to '
          '${target ?? 'no other page'}', () {
        final account = SignedOut(endedByServer: ended);

        // The profile of nobody is always unknown, but it must not matter.
        for (final setup in ProfileSetup.values) {
          expect(
            redirectFor(
              account,
              Uri.parse(location),
              setup: setup,
              isSignInLost: false,
              isCodeSent: true,
            ),
            target,
          );
        }
      });
    }
  }

  // Where somebody goes who has a profile, has none yet, or whose profile is not loaded.
  for (final (location, done, missing, unknown) in const [
    ('/', null, '/profile-setup', null),
    ('/groups', null, '/profile-setup', null),
    ('/friends', null, '/profile-setup?from=%2Ffriends', null),
    (
      '/friends?from=%2Faccount',
      null,
      '/profile-setup?from=%2Ffriends%3Ffrom%3D%252Faccount',
      null,
    ),
    ('/profile-setups', null, '/profile-setup?from=%2Fprofile-setups', null),
    ('/profile-setup', '/groups', null, null),
    ('/profile-setup?from=%2Ffriends', '/friends', null, null),
    ('/profile-setup?from=%2F%2Fexample.com', '/groups', null, null),
    // Would lead round in circles.
    ('/profile-setup?from=%2Fprofile-setup', '/groups', null, null),
    ('/profile-setup?from=%2Fwelcome', '/groups', null, null),
    ('/welcome', '/groups', '/profile-setup', '/groups'),
    (
      '/welcome?from=%2Ffriends',
      '/friends',
      '/profile-setup?from=%2Ffriends',
      '/friends',
    ),
    // Not a page of the app.
    ('/welcome?from=', '/groups', '/profile-setup', '/groups'),
    ('/welcome?from=friends', '/groups', '/profile-setup', '/groups'),
    (
      '/welcome?from=https%3A%2F%2Fexample.com%2Ffriends',
      '/groups',
      '/profile-setup',
      '/groups',
    ),
    (
      '/welcome?from=%2F%2Fexample.com%2Ffriends',
      '/groups',
      '/profile-setup',
      '/groups',
    ),
    (
      '/welcome?from=%2F%2F%2Fexample.com',
      '/groups',
      '/profile-setup',
      '/groups',
    ),
    // Uri tidies this one up to //example.com, still without a host.
    (
      '/welcome?from=%2F.%2F%2Fexample.com',
      '/groups',
      '/profile-setup',
      '/groups',
    ),
    (
      '/welcome?from=javascript%3Aalert(1)',
      '/groups',
      '/profile-setup',
      '/groups',
    ),
    ('/welcome?from=%3A%3A', '/groups', '/profile-setup', '/groups'),
    // Would lead round in circles.
    ('/welcome?from=%2Fwelcome', '/groups', '/profile-setup', '/groups'),
    ('/welcome?from=%2Fwelcome%2Fcode', '/groups', '/profile-setup', '/groups'),
    ('/welcome?from=%2Fprofile-setup', '/groups', '/profile-setup', '/groups'),
  ]) {
    for (final (setup, target) in [
      (ProfileSetup.done, done),
      (ProfileSetup.missing, missing),
      (ProfileSetup.unknown, unknown),
    ]) {
      for (final isLost in [false, true]) {
        test('signed in${isLost ? ', but the sign-in is lost' : ''}, profile '
            '${setup.name}, at $location goes to '
            '${target ?? 'no other page'}', () {
          expect(
            redirectFor(
              const SignedIn('ana', canSync: true),
              Uri.parse(location),
              setup: setup,
              isSignInLost: isLost,
              isCodeSent: true,
            ),
            target,
          );
        });
      }
    }
  }

  // Without this, somebody whose sign-in is lost could only sign out and lose what was not sent.
  for (final setup in ProfileSetup.values) {
    test('only whose sign-in is lost may sign in again, profile '
        '${setup.name}', () {
      String? target(String location, {required bool isLost}) => redirectFor(
        const SignedIn('ana', canSync: true),
        Uri.parse(location),
        setup: setup,
        isSignInLost: isLost,
        isCodeSent: true,
      );
      const email = '/welcome/email?from=%2Ffriends';
      const code = '/welcome/code?from=%2Fgroups%3Fx%3D1%26y%3D2';

      expect(target(email, isLost: true), isNull);
      expect(target(code, isLost: true), isNull);
      final isMissing = setup == ProfileSetup.missing;
      expect(
        target(email, isLost: false),
        isMissing ? '/profile-setup?from=%2Ffriends' : '/friends',
      );
      expect(
        target(code, isLost: false),
        isMissing
            ? '/profile-setup?from=%2Fgroups%3Fx%3D1%26y%3D2'
            : '/groups?x=1&y=2',
      );
    });
  }

  test('the page for the code needs a code that was sent', () {
    for (final (location, target) in [
      ('/welcome/code', '/welcome/email'),
      ('/welcome/code?from=%2Ffriends', '/welcome/email?from=%2Ffriends'),
      ('/welcome/email', null),
      ('/welcome', null),
    ]) {
      for (final account in const [
        SignedOut(),
        SignedIn('ana', canSync: false),
      ]) {
        // Who is signed in has no business on the welcome page itself.
        if (account is SignedIn && location == '/welcome') continue;
        expect(
          redirectFor(
            account,
            Uri.parse(location),
            setup: ProfileSetup.unknown,
            isSignInLost: account is SignedIn,
            isCodeSent: false,
          ),
          target,
        );
      }
    }
  });

  test('a query is readable unless the link is damaged', () {
    expect(hasReadableQuery(Uri.parse('/friends')), isTrue);
    expect(hasReadableQuery(Uri.parse('/friends?x=%C3%A4&y=100%')), isTrue);
    expect(hasReadableQuery(Uri.parse('/friends?x=%FF')), isFalse);
  });

  test('a page that somebody wanted survives the sign-in and the profile', () {
    for (final page in ['/friends', '/groups?x=1&y=ä%20b', '/account?q=%2F']) {
      String? next(AccountState account, String from, ProfileSetup setup) =>
          redirectFor(
            account,
            Uri.parse(from),
            setup: setup,
            isSignInLost: false,
            isCodeSent: true,
          );
      const ana = SignedIn('ana', canSync: true);

      final welcome = next(const SignedOut(), page, ProfileSetup.unknown)!;
      expect(welcome, startsWith('/welcome?from='));
      final open = next(ana, welcome, ProfileSetup.unknown)!;
      expect(open, '${Uri.parse(page)}');
      final setup = next(ana, open, ProfileSetup.missing)!;
      expect(setup, startsWith('/profile-setup?from='));
      expect(next(ana, setup, ProfileSetup.done), '${Uri.parse(page)}');
    }
  });
}
