import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:uuid/uuid.dart';

/// A server, with what the contract has to change in it from outside.
abstract interface class ContractServer {
  /// Creates an account with an empty profile and signs it in on a new device. Without [email], it gets an
  /// address that nobody has used yet.
  Future<ContractPerson> newPerson({String? email});

  Future<void> setStatus(String userId, String status);

  Future<void> setWritesToday(String userId, int writes);

  Future<void> setEpoch(int epoch);

  /// Lets the server forget the requests of [userId], as it does after 90 days.
  Future<void> forgetRequestsOf(String userId);

  Future<void> deleteAccount(String userId);
}

/// Somebody with an account and an app.
abstract class ContractPerson {
  String get userId;
  String get email;
  SyncApi get api;

  /// The answer of `sync_group` for a question that the app itself never asks.
  Future<Json?> page(String groupId, {int? after, int? limit});

  /// Ends the sign-in on the device of [api].
  Future<void> signOut();

  final deviceId = const Uuid().v4();

  /// The number of the last change on the device.
  var lastSeq = 0;

  /// The next request of the device.
  SyncRequest request(
    String function,
    Json payload, {
    String? opId,
    int? seq,
    String? deviceId,
  }) => SyncRequest(
    function: function,
    opId: opId ?? const Uuid().v4(),
    deviceId: deviceId ?? this.deviceId,
    seq: seq ?? ++lastSeq,
    payload: payload,
  );

  /// Sends the next request of the device.
  Future<Answer> send(
    String function,
    Json payload, {
    String? opId,
    int? seq,
    String? deviceId,
  }) => resend(
    request(function, payload, opId: opId, seq: seq, deviceId: deviceId),
  );

  Future<Answer> resend(SyncRequest request) async {
    final answer = await api.save(request);
    return (answer.result, answer.rev);
  }

  /// Everything in the group [groupId].
  Future<SyncPage> read(String groupId, {int after = 0}) async =>
      (await api.group(groupId, after: after))!;

  /// The member [memberId] as this person sees them.
  Future<Json> memberIn(String groupId, String memberId) async =>
      (await read(groupId)).members
          .singleWhere((member) => member['id'] == memberId);

  /// The number of the group [groupId] in the overview. Null: it is not there.
  Future<int?> numberOf(String groupId) async =>
      (await api.overview()).groups[groupId];
}

/// What a request has got, with the number of the row.
typedef Answer = (SyncResult, int?);

Answer ok([int? rev]) => (SyncResult.ok, rev);
Answer gone([int? rev]) => (SyncResult.gone, rev);
Answer stale([int? rev]) => (SyncResult.stale, rev);

Matcher failsWith(SyncProblem problem, String code) => throwsA(
  isA<SyncFailure>()
      .having((failure) => failure.problem, 'problem', problem)
      .having((failure) => failure.code, 'code', code),
);

/// The server does not accept a change, with this [key] of the contract.
Matcher isRefused(String key) => failsWith(SyncProblem.rejected, key);

/// The person has done too much today. The app tries again later.
final hasReachedDailyLimit = failsWith(SyncProblem.later, 'daily_limit');

final hasAccountDisabled = failsWith(
  SyncProblem.accountDisabled,
  'account_disabled',
);

/// The people of the tests, with an account on the same server.
///
/// Every test makes its own groups, so the order of the tests does not matter.
class ContractWorld {
  late ContractServer server;

  /// Ben and Dan are friends of Ana, but not of each other.
  late ContractPerson ana;
  late ContractPerson ben;
  late ContractPerson dan;

  /// Nobody's friend and in no group.
  late ContractPerson cleo;

  Future<void> open(ContractServer server) async {
    this.server = server;
    ana = await newPerson('Ana Silva');
    ben = await newPerson('Ben Roth');
    dan = await newPerson('Dan Okoye');
    cleo = await newPerson('Cleo Marin');
    await befriend(ana, ben);
    await befriend(dan, ana);
  }

  Future<ContractPerson> newPerson(String name) async {
    final person = await server.newPerson();
    await person.send('save_profile', {'display_name': name});
    return person;
  }

  /// Makes two people friends with the functions that the app uses. Returns the id of the friendship.
  Future<String> befriend(
    ContractPerson asking,
    ContractPerson accepting,
  ) async {
    await asking.send('request_friend', {'email': accepting.email});
    final id = await requestFrom(asking, accepting);
    await accepting.send('answer_friend_request', {'id': id, 'accept': true});
    return id;
  }

  /// The id of the open request of [asking], as [asked] sees it.
  Future<String> requestFrom(
    ContractPerson asking,
    ContractPerson asked,
  ) async {
    final requests = (await asked.api.overview()).incomingRequests;
    return requests.singleWhere(
          (request) => request['user_id'] == asking.userId,
        )['id']!
        as String;
  }

  /// A new trip of [owner] in euros. The members come in the order of the lists, each with the next number:
  /// the owner has 1.
  Future<ContractGroup> newGroup(
    ContractPerson owner, {
    List<ContractPerson> friends = const [],
    List<String> placeholders = const [],
  }) async {
    final group = ContractGroup(const Uuid().v4());
    await owner.send('save_group', {
      'id': group.id,
      'name': 'Lisbon Trip',
      'type': 'trip',
      'default_currency': 'EUR',
    });
    for (final friend in friends) {
      await owner.send('save_group_member', group.add(friend));
    }
    for (final name in placeholders) {
      group.placeholders.add(const Uuid().v4());
      await owner.send('save_group_member', {
        'group_id': group.id,
        'id': group.placeholders.last,
        'placeholder_name': name,
      });
    }
    return group;
  }
}

/// A group, with the payloads for what happens in it.
class ContractGroup {
  ContractGroup(this.id);

  final String id;

  /// The member ids of the people without an account.
  final placeholders = <String>[];

  /// The member id of [person].
  String of(ContractPerson person) => const Uuid().v5(id, person.userId);

  Json add(ContractPerson person) => {
    'group_id': id,
    'id': of(person),
    'user_id': person.userId,
  };

  Json remove(ContractPerson person) => {'group_id': id, 'id': of(person)};

  /// An expense that [paid] and [owed] describe, in cents by member id. With one of the two it is the same
  /// for the other one.
  Json expense({
    String? id,
    required Map<String, int> paid,
    Map<String, int>? owed,
    String method = 'exact',
    Map<String, int> weights = const {},
    List<Json> items = const [],
    String currency = 'EUR',
  }) => {
    'id': id ?? const Uuid().v4(),
    'group_id': this.id,
    'description': 'Dinner',
    'total_minor': paid.values.reduce((a, b) => a + b),
    'currency': currency,
    'split_method': method,
    'expense_date': '2026-12-20',
    'payers': [
      for (final MapEntry(key: member, value: amount) in paid.entries)
        {'member_id': member, 'paid_minor': amount},
    ],
    'splits': [
      for (final MapEntry(key: member, value: amount) in (owed ?? paid).entries)
        {'member_id': member, 'owed_minor': amount, 'weight': weights[member]},
    ],
    'items': items,
  };

  Json payment({
    String? id,
    required String from,
    required String to,
    int amount = 1500,
    String currency = 'EUR',
  }) => {
    'id': id ?? const Uuid().v4(),
    'group_id': this.id,
    'from_member': from,
    'to_member': to,
    'amount_minor': amount,
    'currency': currency,
    'method': 'cash',
    'note': null,
    'settled_on': '2026-12-21',
  };

  /// The undo of the payment [paymentId].
  Json undo(String paymentId) => {
    'id': const Uuid().v5(paymentId, 'reversal'),
    'group_id': id,
    'reverses_id': paymentId,
  };
}

/// What every member gets back (above 0) or owes after everything in [page], by member id.
Map<String, int> netsIn(SyncPage page) {
  final nets = {for (final member in page.members) member['id']! as String: 0};
  void add(Object? member, Object? amount, {int sign = 1}) =>
      nets[member! as String] = nets[member]! + sign * (amount! as int);

  for (final expense in page.expenses) {
    if (expense['deleted_at'] != null) continue;
    for (final payer in (expense['payers']! as List).cast<Json>()) {
      add(payer['member_id'], payer['paid_minor']);
    }
    for (final split in (expense['splits']! as List).cast<Json>()) {
      add(split['member_id'], split['owed_minor'], sign: -1);
    }
  }
  for (final payment in page.settlements) {
    add(payment['from_member'], payment['amount_minor']);
    add(payment['to_member'], payment['amount_minor'], sign: -1);
  }
  return nets;
}

/// [row] without the times of the server, after a look at their form.
Json withoutTimes(Json row) {
  final time = RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?\+00:00$');
  for (final key in ['created_at', 'updated_at']) {
    if (row.containsKey(key)) expect(row[key], matches(time), reason: key);
  }
  return {...row}
    ..remove('created_at')
    ..remove('updated_at');
}
