import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/config/app_config.dart';
import 'package:user_app/core/sync/supabase_sync_api.dart';
import 'package:user_app/core/sync/sync_api.dart';

import '../../test/support/contract/contract_world.dart';
import 'local_backend.dart';

/// The real server on this computer, with real accounts.
class RealServer implements ContractServer {
  @override
  Future<ContractPerson> newPerson({String? email}) async {
    final client = SupabaseClient(
      AppConfig.supabaseUrl,
      AppConfig.supabaseAnonKey,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
      postgrestOptions: const PostgrestClientOptions(schema: 'api'),
    );
    addTearDown(client.dispose);
    final address = email ?? newEmail();
    await client.auth.signInWithOtp(email: address);
    await client.auth.verifyOTP(
      email: address,
      token: await codeFor(address),
      type: OtpType.email,
    );
    return _Person(client);
  }

  @override
  Future<void> setStatus(String userId, String status) =>
      sql("update public.profiles set status = '$status' where id = '$userId'");

  @override
  Future<void> setWritesToday(String userId, int writes) => sql(
    "update private.daily_writes set writes = $writes where user_id = '$userId'",
  );

  @override
  Future<void> setEpoch(int epoch) =>
      sql('update private.sync_state set epoch = $epoch');

  @override
  Future<void> forgetRequestsOf(String userId) => sql(
    "with answers as (delete from private.client_ops where user_id = '$userId') "
    "delete from private.device_counters where user_id = '$userId'",
  );

  @override
  Future<void> deleteAccount(String userId) =>
      sql("delete from auth.users where id = '$userId'");

  /// Runs [statement] and returns its rows. No app may do this, so it goes straight to the local database.
  Future<List<Json>> sql(String statement) async {
    final folder = Directory.systemTemp.createTempSync('fairnex_sql');
    try {
      final file = File('${folder.path}/statement.sql')
        ..writeAsStringSync(statement);
      // Without a target, the command uses the local database and never another one.
      final result = await Process.run(
        'supabase',
        ['db', 'query', '-o', 'json', '--agent', 'no', '--file', file.path],
        runInShell: true,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode != 0) throw StateError('${result.stderr}');
      final rows = '${result.stdout}'.trim();
      return rows.startsWith('[')
          ? (jsonDecode(rows) as List<Object?>).cast<Json>()
          : const [];
    } finally {
      folder.deleteSync(recursive: true);
    }
  }
}

class _Person extends ContractPerson {
  _Person(this._client)
    : userId = _client.auth.currentUser!.id,
      email = _client.auth.currentUser!.email!;

  final SupabaseClient _client;

  @override
  final String userId;

  @override
  final String email;

  @override
  late final api = SupabaseSyncApi(_client, userId);

  @override
  Future<Json?> page(String groupId, {int? after, int? limit}) =>
      _client.rpc<Json?>(
        'sync_group',
        params: {'p_group_id': groupId, 'p_after': after, 'p_limit': limit},
      );

  @override
  Future<void> signOut() => _client.auth.signOut();
}
