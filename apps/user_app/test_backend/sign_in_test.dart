// The sign-in of the app against the real server: Supabase Auth and its mails, on this computer.
// Run it with: bash scripts/test_backend.sh
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/config/app_config.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';
import 'package:user_app/main.dart' as app;

import '../test/support/auth_device.dart' show FakePreferences, emptyStorage;

/// Shows the mails that the local Supabase would have sent.
const _mailbox = 'http://127.0.0.1:54324/api/v1';

/// The server sends one mail per second to an address.
const _untilNextMail = Duration(milliseconds: 1100);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The line above cuts tests off from the network. These ones need it.
  HttpOverrides.global = null;
  // They create accounts, so never let them loose on a real project.
  if (!const [
    '127.0.0.1',
    'localhost',
  ].contains(Uri.parse(AppConfig.supabaseUrl).host)) {
    throw StateError('Run this with scripts/test_backend.sh');
  }

  late AuthRepository auth;
  late String email;
  late Map<String, String> notes;

  /// Ends the app and starts it again with what it has saved.
  Future<void> restart() async {
    await pumpEventQueue();
    await Supabase.instance.dispose();
    auth = await app.openAuth(preferences: FakePreferences(notes));
  }

  setUp(() async {
    email = 'test-${DateTime.now().microsecondsSinceEpoch}@example.com';
    notes = {};
    emptyStorage();
    auth = await app.openAuth(preferences: FakePreferences(notes));
    addTearDown(() => Supabase.instance.dispose());
  });

  /// Asks for a code and returns the one in the mail.
  Future<String> newCode() async {
    await auth.requestCode(email);
    return _codeFor(email);
  }

  Future<String> signIn() async {
    await auth.confirmCode(email: email, code: await newCode());
    return (auth.current as SignedIn).userId;
  }

  test('a new person signs in with the code from the mail', () async {
    final code = await newCode();
    expect(code, matches(RegExp(r'^\d{8}$')));
    expect(auth.current, const SignedOut());

    await auth.confirmCode(email: email, code: code);

    final account = auth.current as SignedIn;
    expect(account.canSync, isTrue);
    expect(auth.email, email);
    // The account has its profile, and the database accepts the sign-in.
    final overview = await Supabase.instance.client.rpc<Map<String, Object?>>(
      'sync_overview',
    );
    expect(overview['me'], containsPair('id', account.userId));
  });

  test('a known person gets back into the same account', () async {
    final userId = await signIn();
    await auth.signOut();
    expect(auth.current, const SignedOut());

    await Future<void>.delayed(_untilNextMail);
    expect(await signIn(), userId);
  });

  test('the sign-in survives a restart and a renewal', () async {
    final userId = await signIn();

    await restart();
    expect(auth.current, SignedIn(userId, canSync: true));

    await Supabase.instance.client.auth.refreshSession();
    await restart();
    expect(auth.current, SignedIn(userId, canSync: true));
  });

  test('a wrong and a used code are refused', () async {
    final code = await newCode();
    final wrong = code.startsWith('1')
        ? '2${code.substring(1)}'
        : '1${code.substring(1)}';
    await _expectProblem(
      auth.confirmCode(email: email, code: wrong),
      SignInProblem.wrongOrExpiredCode,
    );
    expect(auth.current, const SignedOut());

    await auth.confirmCode(email: email, code: code);
    await auth.signOut();
    await _expectProblem(
      auth.confirmCode(email: email, code: code),
      SignInProblem.wrongOrExpiredCode,
    );
  });

  test(
    'something that is no address is refused',
    () => _expectProblem(
      auth.requestCode('not an address'),
      SignInProblem.invalidEmail,
    ),
  );

  test('two codes at once are too many', () async {
    await auth.requestCode(email);
    await _expectProblem(
      auth.requestCode(email),
      SignInProblem.tooManyRequests,
    );
  });

  group('with a second device', () {
    late GoTrueClient other;

    /// Signs the same person in on the other device.
    Future<void> signInThere() async {
      other = SupabaseClient(
        AppConfig.supabaseUrl,
        AppConfig.supabaseAnonKey,
        authOptions: const AuthClientOptions(
          autoRefreshToken: false,
          authFlowType: AuthFlowType.implicit,
        ),
      ).auth;
      addTearDown(other.dispose);
      await Future<void>.delayed(_untilNextMail);
      await other.signInWithOtp(email: email);
      await other.verifyOTP(
        email: email,
        token: await _codeFor(email),
        type: OtpType.email,
      );
    }

    test('signing out here leaves the other one alone', () async {
      await signIn();
      await signInThere();

      await auth.signOut();

      expect((await other.refreshSession()).session, isNotNull);
    });

    test('signing out everywhere ends the other one too', () async {
      await signIn();
      await signInThere();

      await auth.signOut(everywhere: true);

      expect(auth.current, const SignedOut());
      await expectLater(other.refreshSession(), throwsA(isA<AuthException>()));
    });

    test('when the other one signs out everywhere, this one notices', () async {
      await signIn();
      await signInThere();

      await other.signOut(scope: SignOutScope.global);
      await expectLater(
        Supabase.instance.client.auth.refreshSession(),
        throwsA(isA<AuthException>()),
      );
      await pumpEventQueue();

      expect(auth.current, const SignedOut(endedByServer: true));
    });
  });
}

Future<void> _expectProblem(Future<void> action, SignInProblem problem) =>
    expectLater(
      action,
      throwsA(
        isA<SignInFailure>().having(
          (failure) => failure.problem,
          'problem',
          problem,
        ),
      ),
    );

final _readMails = <String>{};

/// The code in the next mail to [email]. Reads every mail once.
Future<String> _codeFor(String email) async {
  Future<Map<String, Object?>> get(String path) async =>
      jsonDecode((await http.get(Uri.parse('$_mailbox/$path'))).body)
          as Map<String, Object?>;

  for (var i = 0; i < 50; i++) {
    final found = await get(
      'search?query=${Uri.encodeQueryComponent('to:$email')}',
    );
    for (final mail
        in (found['messages']! as List<Object?>).cast<Map<String, Object?>>()) {
      final id = mail['ID']! as String;
      if (!_readMails.add(id)) continue;
      final text = (await get('message/$id'))['HTML']! as String;
      return RegExp(r'>\s*(\d+)\s*<').firstMatch(text)!.group(1)!;
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  throw StateError('No mail arrived');
}
