import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:user_app/core/config/app_config.dart';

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
