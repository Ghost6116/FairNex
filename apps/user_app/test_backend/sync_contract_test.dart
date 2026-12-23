// The contract of the sync against the real server on this computer: the functions in supabase/migrations.
// Run it with: bash scripts/test_backend.sh
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/config/app_config.dart';
import 'package:user_app/core/sync/supabase_sync_api.dart';

import '../test/support/sync_api_contract.dart';
import 'support/local_backend.dart';

void main() {
  allowLocalBackendOnly();
  syncApiContract(() async => _Server());
}

class _Server implements ContractServer {
  @override
  Future<ContractPerson> newPerson() async {
    final client = SupabaseClient(
      AppConfig.supabaseUrl,
      AppConfig.supabaseAnonKey,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    addTearDown(client.dispose);
    final email = newEmail();
    await client.auth.signInWithOtp(email: email);
    await client.auth.verifyOTP(
      email: email,
      token: await codeFor(email),
      type: OtpType.email,
    );
    return _Person(client);
  }

  @override
  Future<void> setStatus(String userId, String status) => _sql(
    "update public.profiles set status = '$status' where id = '$userId'",
  );

  @override
  Future<void> setWritesToday(String userId, int writes) => _sql(
    "update private.daily_writes set writes = $writes where user_id = '$userId'",
  );

  @override
  Future<void> setEpoch(int epoch) =>
      _sql('update private.sync_state set epoch = $epoch');

  /// No app may do this. So it goes straight to the local database.
  Future<void> _sql(String statement) async {
    final folder = Directory.systemTemp.createTempSync('fairnex_sql');
    try {
      final file = File('${folder.path}/statement.sql')
        ..writeAsStringSync(statement);
      // Without a target, the command uses the local database and never another one.
      final result = await Process.run(
        'supabase',
        ['db', 'query', '--file', file.path],
        runInShell: true,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode != 0) throw StateError('${result.stderr}');
    } finally {
      folder.deleteSync(recursive: true);
    }
  }
}

class _Person implements ContractPerson {
  _Person(this._client) : userId = _client.auth.currentUser!.id;

  final SupabaseClient _client;

  @override
  final String userId;

  @override
  late final api = SupabaseSyncApi(_client, userId);

  @override
  Future<void> signOut() => _client.auth.signOut();
}
