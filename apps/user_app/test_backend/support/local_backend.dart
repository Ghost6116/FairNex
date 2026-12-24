import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/config/app_config.dart';
import 'package:uuid/uuid.dart';

/// Shows the mails that the local Supabase would have sent.
const _mailbox = 'http://127.0.0.1:54324/api/v1';

/// Lets the tests reach the network, but only the Supabase on this computer.
void allowLocalBackendOnly() {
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
}

var _emails = 0;

/// An address that nobody has used yet.
String newEmail() =>
    'test-${DateTime.now().microsecondsSinceEpoch}-${++_emails}@example.com';

final _readMails = <String>{};

/// The code in the next mail to [email]. Reads every mail once.
Future<String> codeFor(String email) async {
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

/// A new person with an account who is signed in, without the start of the app. So a test can have several.
class LocalPerson {
  LocalPerson._(this.email, this.client);

  static Future<LocalPerson> signUp() async {
    final email = newEmail();
    final client = SupabaseClient(
      AppConfig.supabaseUrl,
      AppConfig.supabaseAnonKey,
      postgrestOptions: const PostgrestClientOptions(schema: 'api'),
      // The other flow wants a place to save something.
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    await client.auth.signInWithOtp(email: email);
    await client.auth.verifyOTP(
      email: email,
      token: await codeFor(email),
      type: OtpType.email,
    );
    return LocalPerson._(email, client);
  }

  final String email;
  final SupabaseClient client;

  String get id => client.auth.currentUser!.id;
  String get token => client.auth.currentSession!.accessToken;

  final _deviceId = const Uuid().v4();
  var _requests = 0;

  /// Calls one of the functions that write, like the app does.
  Future<Map<String, Object?>> write(String function, Map<String, Object?> p) =>
      client.rpc<Map<String, Object?>>(
        function,
        params: {
          'p_op_id': const Uuid().v4(),
          'p_device_id': _deviceId,
          'p_device_seq': ++_requests,
          'p': p,
        },
      );

  Future<Map<String, Object?>> overview() =>
      client.rpc<Map<String, Object?>>('sync_overview');
}
