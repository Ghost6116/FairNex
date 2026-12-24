import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_store.dart';
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

part 'database_providers.g.dart';

/// The databases on this device. `main` puts in the real ones, tests some in the memory.
@Riverpod(keepAlive: true)
DatabaseStore databaseStore(Ref ref) =>
    throw UnsupportedError('Override databaseStoreProvider at the start.');

/// The database of the person who uses this device, or null when nobody does.
///
/// When the person changes, the old one is closed and every later query on it fails. So never keep it:
/// always `watch` this provider.
@Riverpod(keepAlive: true)
AppDatabase? currentDatabase(Ref ref) {
  // Only the person counts. Whether they can sync changes more often and must not close anything.
  final userId = ref.watch(
    currentAccountProvider.select(
      (account) => switch (account) {
        SignedIn(:final userId) => userId,
        SignedOut() => null,
      },
    ),
  );
  if (userId == null) return null;

  final database = ref.watch(databaseStoreProvider).open(userId);
  ref.onDispose(() => unawaited(_close(database)));
  return database;
}

/// What [make] returns for the person who uses this device, whose id it gets. Null when nobody does.
T? forCurrentPerson<T extends Object>(
  Ref ref,
  T Function(AppDatabase database, String userId) make,
) {
  final database = ref.watch(currentDatabaseProvider);
  final userId = ref.watch(
    currentAccountProvider.select(
      (account) => account is SignedIn ? account.userId : null,
    ),
  );
  return database == null || userId == null ? null : make(database, userId);
}

Future<void> _close(AppDatabase database) async {
  try {
    await database.close();
  } catch (error, stackTrace) {
    logProblem(
      'The local database could not be closed',
      code: '${error.runtimeType}',
      stackTrace: stackTrace,
    );
  }
}

/// Complete when the current database is open. An error means that the app cannot work on this device.
@Riverpod(keepAlive: true, retry: _never)
class CurrentDatabaseReady extends _$CurrentDatabaseReady {
  // In a browser, opening can hang without an error (github.com/simolus3/drift/issues/3242).
  @override
  Future<void> build() async {
    final database = ref.watch(currentDatabaseProvider);
    if (database == null) return;
    try {
      await database.open().timeout(DeviceDatabaseStore.openLimit);
    } catch (error, stackTrace) {
      // A database that is closed again while it opens is no problem of the device.
      if (ref.mounted) {
        logProblem(
          'The local database cannot be opened',
          code: '${error.runtimeType}',
          stackTrace: stackTrace,
        );
      }
      rethrow;
    }
  }

  /// Something in [database] could not be read. Whoever watches a table that the app cannot do without reports
  /// it here. Otherwise the screens would show nothing, or old data, and nobody would know why.
  Future<void> fail(
    AppDatabase? database,
    Object error,
    StackTrace stackTrace,
  ) async {
    try {
      await future;
    } catch (_) {
      // Then everybody knows already.
      return;
    }
    // The one of the last person says nothing about this one.
    if (database != ref.read(currentDatabaseProvider)) return;
    logProblem(
      'The local database cannot be read',
      code: '${error.runtimeType}',
      stackTrace: stackTrace,
    );
    state = AsyncError(error, stackTrace);
  }
}

/// Riverpod would open it again by itself up to ten times.
Duration? _never(int retryCount, Object error) => null;
