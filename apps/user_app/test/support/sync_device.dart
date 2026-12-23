import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/sync/profile_sync.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_engine.dart';
import 'package:user_app/features/account/data/profile_repository.dart';

import 'fake_sync_server.dart';
import 'memory_databases.dart';

/// A phone or a browser of one person, with its own database.
class SyncDevice {
  /// Connects [userId] to [server].
  SyncDevice(FakeSyncServer server, this.userId)
    : database = MemoryDatabases().open(userId),
      connection = server.connect(userId) {
    addTearDown(database.close);
  }

  final String userId;
  final AppDatabase database;
  final FakeSyncApi connection;

  /// Tests can do something around every request here.
  late final api = WatchedApi(connection);

  late final engine = newEngine();
  late final profiles = ProfileRepository(database, userId);

  /// Another tab of the same browser has its own engine on the same database.
  SyncEngine newEngine() => SyncEngine(
    database: database,
    api: api,
    ownerId: userId,
    kinds: [ProfileSync(database)],
  );

  /// The profile as this device shows it: name, currency, language.
  Future<Object?> profile() async {
    final row = await database.select(database.profiles).getSingleOrNull();
    return row == null
        ? null
        : (row.displayName, row.defaultCurrency, row.locale);
  }

  /// The change that waits or was rejected.
  Future<OutboxRow?> change() =>
      database.select(database.outbox).getSingleOrNull();
}

/// The profile as the server has it: name, currency, language.
Object? savedProfile(FakeSyncServer server, String userId) {
  final profile = server.profileOf(userId);
  return (
    profile['display_name'],
    profile['default_currency'],
    profile['locale'],
  );
}

/// Passes every request on to another connection, unless the test does something else with it.
class WatchedApi implements SyncApi {
  WatchedApi(this._api);

  final SyncApi _api;

  Future<SyncAnswer> Function(
    SyncRequest request,
    Future<SyncAnswer> Function() send,
  )?
  onSave;
  Future<SyncOverview> Function(Future<SyncOverview> Function() send)?
  onOverview;

  @override
  Future<SyncOverview> overview() =>
      onOverview?.call(_api.overview) ?? _api.overview();

  @override
  Future<SyncAnswer> save(SyncRequest request) {
    Future<SyncAnswer> send() => _api.save(request);
    return onSave?.call(request, send) ?? send();
  }
}

/// A test in which waiting takes no time. [FakeAsync.elapse] lets the time pass, and `await pumpEventQueue`
/// does not work in it.
void testInFakeTime(String name, void Function(FakeAsync time) body) =>
    test(name, () => fakeAsync(body));

extension FakeTime on FakeAsync {
  /// Lets [action] finish and returns its result, without moving the time by more than it needs.
  T finish<T>(Future<T> action) {
    late T result;
    Object? error;
    StackTrace? stackTrace;
    var isDone = false;
    action.then<void>(
      (value) {
        result = value;
        isDone = true;
      },
      onError: (Object e, StackTrace s) {
        error = e;
        stackTrace = s;
        isDone = true;
      },
    );
    elapse(Duration.zero);
    for (var i = 0; !isDone && i < 6000; i++) {
      elapse(const Duration(milliseconds: 100));
    }
    if (error != null) Error.throwWithStackTrace(error!, stackTrace!);
    if (!isDone) throw StateError('It does not finish within ten minutes');
    return result;
  }
}
