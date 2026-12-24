import 'package:expense_core/expense_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/ids.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/expenses/data/expense_repository.dart';
import 'package:user_app/features/expenses/domain/day.dart';
import 'package:user_app/features/expenses/domain/expense.dart';
import 'package:user_app/features/groups/domain/group_type.dart';
import 'package:user_app/features/settle_up/data/settlement_repository.dart';
import 'package:user_app/features/settle_up/domain/payment_method.dart';

import 'fake_sync_server.dart';
import 'sync_device.dart';

const ana = 'a11a0000-0000-4000-8000-000000000001';
const ben = 'b0b00000-0000-4000-8000-000000000002';
const cleo = 'c1e00000-0000-4000-8000-000000000009';
const offline = SyncFailure(SyncProblem.offline, 'no_answer');

/// Ana, Ben and Cleo have a profile and are friends of each other.
FakeSyncServer serverWithFriends() {
  final server = FakeSyncServer();
  for (final (id, name) in [(ana, 'Ana'), (ben, 'Ben'), (cleo, 'Cleo')]) {
    server.profileOf(id).addAll({
      'display_name': name,
      'default_currency': 'EUR',
    });
  }
  return server
    ..befriend(ana, ben)
    ..befriend(ana, cleo)
    ..befriend(cleo, ben);
}

Future<void> sync(SyncDevice device) async =>
    expect(await device.engine.run(), isNull);

/// A device without a connection.
void goOffline(SyncDevice device) => device.api
  ..onOverview = ((send) => throw offline)
  ..onGroup = ((groupId, after, send) => throw offline)
  ..onSave = (request, send) => throw offline;

void goOnline(SyncDevice device) => device.api
  ..onOverview = null
  ..onGroup = null
  ..onSave = null;

/// All devices show what the server has, and nothing waits.
Future<void> expectEqual(List<SyncDevice> devices) async {
  for (final device in devices) {
    await sync(device);
  }
  for (final device in devices) {
    await sync(device);
    expect(
      await device.groupsHere(),
      await groupsAtServer(device.server, device.userId),
    );
    expect(await device.changes(), isEmpty);
  }
}

Future<String> newTrip(SyncDevice device, {Set<String> friends = const {}}) =>
    device.groups.create(
      name: 'Lisbon',
      type: GroupType.trip,
      currency: 'EUR',
      friendIds: friends,
    );

/// The member id of the person [userId] in a group.
String memberOf(String groupId, String userId) =>
    memberIdOf(groupId: groupId, userId: userId);

/// Saves an expense in euros on [device], split equally between [among], and returns its id. All people are
/// member ids.
Future<String> spend(
  SyncDevice device,
  String groupId, {
  required String payer,
  required Set<String> among,
  int amount = 3000,
  String currency = 'EUR',
  String description = 'Dinner',
  String? id,
}) async {
  final total = Money(amount, currency);
  final draft = ExpenseDraft(
    id: id ?? ExpenseRepository.newId(),
    groupId: groupId,
    description: description,
    total: total,
    day: Day(2026, 12, 20),
    paid: {payer: total},
    split: EqualSplit(among),
  );
  await device.expenses.save(draft);
  return draft.id;
}

/// Records a payment in euros on [device] and returns its id.
Future<String> pay(
  SyncDevice device,
  String groupId, {
  required String from,
  required String to,
  int amount = 1500,
}) async {
  final id = SettlementRepository.newId();
  await device.payments.record(
    id: id,
    groupId: groupId,
    fromMember: from,
    toMember: to,
    amount: Money(amount, 'EUR'),
    method: PaymentMethod.cash,
    day: Day(2026, 12, 21),
  );
  return id;
}
