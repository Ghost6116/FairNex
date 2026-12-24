import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:expense_core/expense_core.dart' show Debt;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/sync/expense_sync.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_engine.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/expenses/data/expense_repository.dart';
import 'package:user_app/features/friends/data/friend_repository.dart';
import 'package:user_app/features/groups/data/group_repository.dart';
import 'package:user_app/features/groups/domain/group.dart';
import 'package:user_app/features/settle_up/data/settlement_repository.dart';
import 'package:uuid/uuid.dart';

import 'fake_sync_server.dart';
import 'memory_databases.dart';

/// A phone or a browser of one person, with its own database.
class SyncDevice {
  /// Connects [userId] to [server].
  SyncDevice(this.server, this.userId)
    : database = MemoryDatabases().open(userId),
      connection = server.connect(userId) {
    addTearDown(database.close);
  }

  final FakeSyncServer server;
  final String userId;
  final AppDatabase database;
  final FakeSyncApi connection;

  /// Tests can do something around every request here.
  late final api = WatchedApi(connection);

  late final engine = newEngine();
  late final profiles = ProfileRepository(database, userId);
  late final groups = GroupRepository(database, userId);
  late final expenses = ExpenseRepository(database, userId);
  late final payments = SettlementRepository(database, userId);
  late final friends = FriendRepository(database, userId);

  /// Another tab of the same browser has its own engine on the same database.
  SyncEngine newEngine() =>
      SyncEngine(database: database, api: api, ownerId: userId);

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

  /// Every change that waits or was rejected, the oldest first.
  Future<List<OutboxRow>> changes() => (database.select(
    database.outbox,
  )..orderBy([(row) => OrderingTerm.asc(row.seq)])).get();

  /// The groups as this device shows them, with all amounts. Compare it with [groupsAtServer].
  Future<Map<String, Object?>> groupsHere() async {
    final members = await database.select(database.groupMembers).get();
    final expenses = await database.select(database.expenses).get();
    final payments = await database.select(database.settlements).get();
    final contents = {
      for (final row in expenses)
        row.id: await ExpenseSync(database).contentOf(row.id),
    };
    return {
      for (final group in await database.select(database.groups).get())
        group.id: {
          'expenses': {
            for (final row in expenses)
              if (row.groupId == group.id)
                row.id: jsonEncode([
                  row.rev,
                  ...contents[row.id]!.values,
                  row.createdBy,
                  row.updatedBy,
                  row.createdAt.toIso8601String(),
                ]),
          },
          'payments': {
            for (final row in payments)
              if (row.groupId == group.id)
                row.id: (
                  row.rev,
                  row.fromMember,
                  row.toMember,
                  row.amountMinor,
                  row.currency,
                  row.method.name,
                  row.note,
                  row.settledOn,
                  row.reversesId,
                  row.createdBy,
                  row.createdAt.toIso8601String(),
                ),
          },
          'nets': await netsIn(group.id),
          'name': group.name,
          'type': group.type.name,
          'currency': group.defaultCurrency,
          'simplify': group.simplifyDebts,
          'isComplete': group.isComplete,
          'members': {
            for (final member in members)
              if (member.groupId == group.id)
                member.id: (
                  member.userId,
                  member.name,
                  member.isOwner,
                  member.hasLeft,
                ),
          },
        },
    };
  }

  /// The balances of a group as the screens show them, in minor units by member id. Null: it is still loading.
  Future<Map<String, int>?> netsIn(String groupId) async {
    final balances = (await group(groupId)).balances;
    if (balances == null) return null;
    int sum(Iterable<Debt> debts) =>
        debts.fold(0, (sum, debt) => sum + debt.amount.amountMinor);
    return {
      for (final MapEntry(key: id, value: net) in balances.nets.entries)
        id: () {
          // Who owes whom always adds up to the balance.
          final debts = balances.debts;
          expect(
            sum(debts.where((debt) => debt.creditor == id)) -
                sum(debts.where((debt) => debt.debtor == id)),
            net.amountMinor,
          );
          return net.amountMinor;
        }(),
    };
  }

  /// The group [groupId] as the screens get it.
  Future<GroupDetails> group(String groupId) async =>
      (await groups.watch(groupId).first)!;

  /// The active members of [groupId] by name.
  Future<List<String?>> namesIn(String groupId) async => [
    for (final member in (await group(groupId)).members)
      if (!member.hasLeft) member.name,
  ];

  /// Calls a [function] that works only online, like the buttons "Leave" or "Delete".
  Future<SyncAnswer> call(String function, Json payload) async {
    final state = await database.select(database.syncState).getSingle();
    return connection.save(
      SyncRequest(
        function: function,
        opId: const Uuid().v4(),
        deviceId: state.deviceId,
        seq: await database.nextSeq(),
        payload: payload,
      ),
    );
  }
}

/// The groups of [userId] as the server has them, in the form of [SyncDevice.groupsHere].
Future<Map<String, Object?>> groupsAtServer(
  FakeSyncServer server,
  String userId,
) async => {
  for (final groupId in (await server.connect(userId).overview()).groups.keys)
    groupId: switch (_everythingIn(server, userId, groupId)) {
      {
        'group': final Json group,
        'members': final List<Json> members,
        'expenses': final List<Json> expenses,
        'settlements': final List<Json> payments,
      } =>
        {
          'expenses': {
            for (final row in expenses)
              row['id']: jsonEncode([
                row['rev'],
                row['id'],
                groupId,
                for (final key in [
                  'description',
                  'total_minor',
                  'currency',
                  'split_method',
                  'expense_date',
                  'payers',
                  'splits',
                ])
                  row[key],
                [
                  for (final item in row['items']! as List<Json>)
                    {...item}..remove('position'),
                ],
                if (row['deleted_at'] != null) true,
                row['created_by'],
                row['updated_by'],
                _time(row['created_at']),
              ]),
          },
          'payments': {
            for (final row in payments)
              row['id']: (
                row['rev'],
                row['from_member'],
                row['to_member'],
                row['amount_minor'],
                row['currency'],
                row['method'],
                row['note'],
                row['settled_on'],
                row['reverses_id'],
                row['created_by'],
                _time(row['created_at']),
              ),
          },
          'nets': server.balancesOf(groupId),
          'name': group['name'],
          'type': group['type'],
          'currency': group['default_currency'],
          'simplify': group['simplify_debts'],
          'isComplete': true,
          'members': {
            for (final member in members)
              member['id']: (
                member['user_id'],
                member['name'],
                member['role'] == 'owner',
                member['deleted_at'] != null,
              ),
          },
        },
      final page => throw StateError('No page of $groupId: $page'),
    },
};

String _time(Object? time) => DateTime.parse(time! as String).toIso8601String();

/// All pages of a group in one.
Json _everythingIn(FakeSyncServer server, String userId, String groupId) {
  final expenses = <Json>[];
  final settlements = <Json>[];
  var after = 0;
  while (true) {
    final page = server.pageOf(userId, groupId, after: after)!;
    expenses.addAll(page['expenses']! as List<Json>);
    settlements.addAll(page['settlements']! as List<Json>);
    if (page['has_more'] == false) {
      return {...page, 'expenses': expenses, 'settlements': settlements};
    }
    after = page['next_after']! as int;
  }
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
  Future<SyncPage?> Function(
    String groupId,
    int after,
    Future<SyncPage?> Function() send,
  )?
  onGroup;

  @override
  Future<SyncOverview> overview() =>
      onOverview?.call(_api.overview) ?? _api.overview();

  @override
  Future<SyncPage?> group(String groupId, {required int after}) {
    Future<SyncPage?> send() => _api.group(groupId, after: after);
    return onGroup?.call(groupId, after, send) ?? send();
  }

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
