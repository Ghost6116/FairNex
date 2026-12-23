// What the API of the real server shows, over HTTP like a changed app would ask: the functions in the
// schema api and nothing else.
// Run it with: bash scripts/test_backend.sh
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/backend/supabase_backend.dart';
import 'package:user_app/core/config/app_config.dart';

import '../test/support/auth_device.dart' show emptyStorage;
import 'support/local_backend.dart';

const _tables = [
  'profiles',
  'friendships',
  'groups',
  'group_members',
  'expenses',
  'expense_payers',
  'expense_splits',
  'expense_items',
  'expense_item_members',
  'settlements',
  'comments',
  'activity_log',
];

void main() {
  allowLocalBackendOnly();

  late SupabaseClient client;

  setUpAll(() async {
    emptyStorage();
    client = await startSupabase(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
      httpClient: http.Client(),
    );
    final email = newEmail();
    await client.auth.signInWithOtp(email: email);
    await client.auth.verifyOTP(
      email: email,
      token: await codeFor(email),
      type: OtpType.email,
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  test('the client of the app reaches the functions', () async {
    final overview = await client.rpc<Map<String, Object?>>('sync_overview');

    expect(overview['me'], containsPair('id', client.auth.currentUser!.id));
  });

  test('the API describes functions and no table', () async {
    final description = await _ask(
      'GET',
      'rest/v1/',
      token: client.auth.currentSession!.accessToken,
    );

    final paths = (description.body['paths']! as Map<String, Object?>).keys;
    expect(paths, contains('/rpc/sync_overview'));
    expect(
      paths.where((path) => path != '/' && !path.startsWith('/rpc/')),
      isEmpty,
    );
  });

  for (final isSignedIn in [true, false]) {
    group(isSignedIn ? 'signed in' : 'not signed in', () {
      Future<_Answer> ask(String method, String path, {String? schema}) => _ask(
        method,
        path,
        schema: schema,
        token: isSignedIn ? client.auth.currentSession!.accessToken : null,
      );

      test('a function', () async {
        // Without the name of a schema, the API takes the only one that it shows.
        for (final schema in [null, 'api']) {
          final answer = await ask(
            'POST',
            'rest/v1/rpc/sync_overview',
            schema: schema,
          );
          expect((
            answer.status,
            answer.code,
          ), isSignedIn ? (200, null) : (401, '42501'));
        }
      });

      for (final function in ['no_such_function', 'begin_write', 'graphql']) {
        test('no function $function', () async {
          final answer = await ask('POST', 'rest/v1/rpc/$function');
          expect((answer.status, answer.code), (404, 'PGRST202'));
        });
      }

      test('no table, neither for reading nor for writing', () async {
        for (final table in _tables) {
          for (final method in ['GET', 'POST', 'PATCH', 'DELETE']) {
            final answer = await ask(method, 'rest/v1/$table');
            expect(
              (answer.status, answer.code),
              (404, 'PGRST205'),
              reason: '$method $table',
            );
          }
        }
      });

      for (final schema in ['public', 'private', 'auth', 'graphql_public']) {
        test('nothing in the schema $schema', () async {
          for (final (method, path) in [
            ('GET', 'groups'),
            ('POST', 'groups'),
            ('POST', 'rpc/sync_overview'),
          ]) {
            final answer = await ask(method, 'rest/v1/$path', schema: schema);
            expect(
              (answer.status, answer.code),
              (406, 'PGRST106'),
              reason: '$method $path',
            );
          }
        });
      }

      test('no GraphQL', () async {
        final answer = await ask('POST', 'graphql/v1');
        expect((answer.status, answer.code), (406, 'PGRST106'));
      });
    });
  }
}

class _Answer {
  _Answer(this.status, this.body);

  final int status;
  final Map<String, Object?> body;

  String? get code => body['code'] as String?;
}

/// Sends a request in the name of whoever has this [token].
Future<_Answer> _ask(
  String method,
  String path, {
  String? token,
  String? schema,
}) async {
  final request =
      http.Request(method, Uri.parse('${AppConfig.supabaseUrl}/$path'))
        ..headers.addAll({
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': ?(token == null ? null : 'Bearer $token'),
          (method == 'GET' ? 'Accept-Profile' : 'Content-Profile'): ?schema,
        });
  if (method != 'GET') {
    request
      ..headers['Content-Type'] = 'application/json'
      ..body = '{}';
  }
  final response = await http.Response.fromStream(await request.send());
  return _Answer(
    response.statusCode,
    jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, Object?>,
  );
}
