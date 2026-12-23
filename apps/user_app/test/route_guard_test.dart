import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/router/route_guard.dart';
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
  ]) {
    for (final ended in [true, false]) {
      test('signed out${ended ? ' by the server' : ''}, at $location goes to '
          '${target ?? 'no other page'}', () {
        final account = SignedOut(endedByServer: ended);

        expect(
          redirectFor(account, Uri.parse(location), isCodeSent: true),
          target,
        );
      });
    }
  }

  for (final (location, target) in const [
    ('/', null),
    ('/groups', null),
    ('/friends?from=%2Faccount', null),
    ('/welcome', '/groups'),
    ('/welcome/email', '/groups'),
    ('/welcome?from=%2Ffriends', '/friends'),
    ('/welcome/code?from=%2Fgroups%3Fx%3D1%26y%3D2', '/groups?x=1&y=2'),
    // Not a page of the app.
    ('/welcome?from=', '/groups'),
    ('/welcome?from=friends', '/groups'),
    ('/welcome?from=https%3A%2F%2Fexample.com%2Ffriends', '/groups'),
    ('/welcome?from=%2F%2Fexample.com%2Ffriends', '/groups'),
    ('/welcome?from=%2F%2F%2Fexample.com', '/groups'),
    // Uri tidies this one up to //example.com, still without a host.
    ('/welcome?from=%2F.%2F%2Fexample.com', '/groups'),
    ('/welcome?from=javascript%3Aalert(1)', '/groups'),
    ('/welcome?from=%3A%3A', '/groups'),
    // Would lead round in circles.
    ('/welcome?from=%2Fwelcome', '/groups'),
    ('/welcome?from=%2Fwelcome%2Fcode', '/groups'),
  ]) {
    for (final canSync in [true, false]) {
      test('signed in, ${canSync ? 'with' : 'without'} sync, at $location goes '
          'to ${target ?? 'no other page'}', () {
        final account = SignedIn('ana', canSync: canSync);

        expect(
          redirectFor(account, Uri.parse(location), isCodeSent: true),
          target,
        );
      });
    }
  }

  test('the page for the code needs a code that was sent', () {
    for (final (location, target) in [
      ('/welcome/code', '/welcome/email'),
      ('/welcome/code?from=%2Ffriends', '/welcome/email?from=%2Ffriends'),
      ('/welcome/email', null),
      ('/welcome', null),
    ]) {
      expect(
        redirectFor(const SignedOut(), Uri.parse(location), isCodeSent: false),
        target,
      );
    }
  });

  test('a query is readable unless the link is damaged', () {
    expect(hasReadableQuery(Uri.parse('/friends')), isTrue);
    expect(hasReadableQuery(Uri.parse('/friends?x=%C3%A4&y=100%')), isTrue);
    expect(hasReadableQuery(Uri.parse('/friends?x=%FF')), isFalse);
  });

  test(
    'a page that somebody wanted survives the way to the sign-in and back',
    () {
      for (final page in [
        '/friends',
        '/groups?x=1&y=ä%20b',
        '/account?q=%2F',
      ]) {
        final welcome = redirectFor(
          const SignedOut(),
          Uri.parse(page),
          isCodeSent: false,
        )!;
        final back = redirectFor(
          const SignedIn('ana', canSync: true),
          Uri.parse(welcome),
          isCodeSent: true,
        );

        expect(back, '${Uri.parse(page)}');
      }
    },
  );
}
