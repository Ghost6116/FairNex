import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/sync/browser_native.dart'
    if (dart.library.js_interop) 'package:user_app/core/sync/browser_web.dart';
import 'package:user_app/core/sync/supabase_sync_api.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_runner.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

part 'sync_providers.g.dart';

/// The connection to the server for the person with the id [userId]. Tests put in a fake server.
@Riverpod(keepAlive: true)
SyncApi syncApi(Ref ref, String userId) =>
    SupabaseSyncApi(Supabase.instance.client, userId);

/// The sync of the person who uses this device. Null while nobody does, or while the database opens.
///
/// Something has to listen to it all the time. `FairNexApp` does.
@Riverpod(keepAlive: true)
SyncRunner? syncRunner(Ref ref) {
  String? userIdOf(AccountState account) =>
      account is SignedIn ? account.userId : null;

  final userId = ref.watch(currentAccountProvider.select(userIdOf));
  final database = ref.watch(currentDatabaseProvider);
  final isOpen = ref.watch(
    currentDatabaseReadyProvider.select(
      (ready) => !ready.isLoading && !ready.hasError,
    ),
  );
  if (userId == null || database == null || !isOpen) return null;

  final runner = SyncRunner(
    database: database,
    api: ref.watch(syncApiProvider(userId)),
    ownerId: userId,
  );
  void sync() => unawaited(runner.syncNow());
  // The same person has signed in again, or the saved sign-in is lost.
  ref.listen(currentAccountProvider, (_, account) {
    if (userIdOf(account) == userId) sync();
  });
  final lifecycle = AppLifecycleListener(onResume: sync);
  final stopListening = whenBrowserIsOnline(sync);
  ref.onDispose(() {
    lifecycle.dispose();
    stopListening();
    runner.dispose();
  });
  return runner;
}

/// What the screens show about the sync.
@Riverpod(keepAlive: true)
class CurrentSyncStatus extends _$CurrentSyncStatus {
  @override
  SyncStatus build() {
    final runner = ref.watch(syncRunnerProvider);
    if (runner == null) return const SyncStatus();
    final database = ref.watch(currentDatabaseProvider);
    final ready = ref.watch(currentDatabaseReadyProvider.notifier);
    final changes = runner.statuses.listen(
      (status) => state = status,
      onError: (Object error, StackTrace stackTrace) =>
          ready.fail(database, error, stackTrace),
    );
    ref.onDispose(changes.cancel);
    return runner.status;
  }
}
