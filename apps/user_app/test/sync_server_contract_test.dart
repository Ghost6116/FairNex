import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:uuid/uuid.dart';

import 'support/contract/contract_world.dart';
import 'support/contract/reading_rules.dart';
import 'support/contract/worked_example.dart';
import 'support/fake_sync_server.dart';
import 'support/sync_api_contract.dart';

/// The fake server keeps the contract. The real one does the same in test_backend/.
void main() {
  syncApiContract(() async => _Server());

  group('the worked example', () {
    const example = WorkedExample();

    test('has the ids that the contract names', () {
      expect(example.anaAsMember, 'd5089821-ec6e-5ec3-a97c-3512e2c1324b');
      expect(example.benAsMember, '3cd922ad-efeb-5cb7-ab1e-266b5834763a');
      expect(example.undo, '37f2cb5f-92f0-5fb3-a426-87cee448f39f');
      expect(example.hiddenGroup, '4264b7ab-a6df-5ff4-8e14-f2f6648c01db');
    });

    test('works with exactly these ids', () async {
      final server = _Server();
      final ana = server.personWith(example.ana);
      final ben = server.personWith(example.ben);
      await ana.send('save_profile', {'display_name': 'Ana Silva'});
      await ben.send('save_profile', {'display_name': 'Ben Roth'});
      server.fake.befriend(example.ana, example.ben);

      await tellWorkedExample(example, ana, ben);

      expect(server.fake.balancesOf(example.group), {
        example.anaAsMember: 1500,
        example.benAsMember: -1500,
      });
    });
  });

  test('a restored backup brings back what was there, with lower '
      'numbers', () async {
    final server = _Server();
    final ana = await server.newPerson();
    final world = ContractWorld()..server = server;
    final trip = await world.newGroup(ana);
    final dinner = trip.expense(paid: {trip.of(ana): 900});
    final request = ana.request('save_expense', dinner);
    await ana.resend(request);
    final before = await ana.page(trip.id);
    final restore = server.fake.backup();

    await ana.send('save_expense', {...dinner, 'deleted': true});
    await world.newGroup(ana);
    for (var i = 0; i < 2; i++) {
      restore();

      expect(await ana.page(trip.id), before);
      final overview = await ana.api.overview();
      expect(overview.epoch, 2 + i);
      expect(overview.groups, {trip.id: 2});
      expect(await ana.resend(request), ok(2), reason: 'The stored answer');
      await ana.send('save_expense', {...dinner, 'deleted': true});
    }
  });

  test('a page is as large as the test wants', () async {
    final server = _Server()..fake.pageSize = 1;
    final ana = await server.newPerson();
    final world = ContractWorld()..server = server;
    final trip = await world.newGroup(ana);
    for (var i = 1; i <= 2; i++) {
      await ana.send('save_expense', trip.expense(paid: {trip.of(ana): i}));
    }

    final page = await ana.read(trip.id);

    expect((page.expenses.length, page.nextAfter), (1, 2));
    expect(page.hasMore, isTrue);
  });

  // For the real server, supabase/tests checks the nightly jobs.
  group('what is deleted for good after 90 days', () {
    late _Server server;
    late ContractWorld world;
    late ContractPerson ana;
    late ContractPerson ben;
    late ContractGroup trip;
    late String friendship;

    setUp(() async {
      server = _Server();
      world = ContractWorld()..server = server;
      ana = await server.newPerson();
      ben = await server.newPerson();
      friendship = await world.befriend(ana, ben);
      trip = await world.newGroup(ana, friends: [ben], placeholders: ['Tom']);
    });

    Future<String> hiddenGroup() async =>
        (await ben.api.overview()).friends.single['direct_group_id']! as String;

    test('nothing that somebody can still open', () async {
      final hidden = await hiddenGroup();
      final before = await ben.page(trip.id);
      server.fake.cleanUp();
      expect(await ben.page(trip.id), before);
      expect(await ben.numberOf(hidden), 1);

      await server.setStatus(ben.userId, 'disabled');
      await server.deleteAccount(ana.userId);
      server.fake.cleanUp();

      await server.setStatus(ben.userId, 'active');
      expect((await ben.api.overview()).groups.keys, {trip.id, hidden});
    });

    test('a deleted group, whose id nobody can use again', () async {
      await ana.send('delete_group', {'group_id': trip.id});
      server.fake.cleanUp();

      await expectLater(
        ana.send('save_group', {
          'id': trip.id,
          'name': 'Lisbon',
          'type': 'trip',
          'default_currency': 'EUR',
        }),
        isRefused('not_a_member'),
      );
    });

    test('a group without anybody who has an account', () async {
      await ben.send('remove_group_member', trip.remove(ben));
      await server.deleteAccount(ana.userId);
      expect(server.fake.balancesOf(trip.id), hasLength(3));

      server.fake.cleanUp();

      expect(server.fake.balancesOf(trip.id), isEmpty);
    });

    test('a hidden group only when it can never open again', () async {
      final hidden = await hiddenGroup();
      await ana.send('remove_friend', {'id': friendship});
      server.fake.cleanUp();
      expect(server.fake.balancesOf(hidden), hasLength(2));
      await world.befriend(ana, ben);
      expect(await ben.numberOf(hidden), 3);

      await server.deleteAccount(ana.userId);
      server.fake.cleanUp();
      expect(server.fake.balancesOf(hidden), hasLength(2));
      await server.deleteAccount(ben.userId);
      server.fake.cleanUp();
      expect(server.fake.balancesOf(hidden), isEmpty);
    });

    test('a request that nobody has answered', () async {
      final cleo = await server.newPerson();
      await cleo.send('request_friend', {'email': ana.email});
      final id = await world.requestFrom(cleo, ana);
      server.fake.cleanUp();

      expect((await cleo.api.overview()).outgoingRequests, isEmpty);
      expect((await ana.api.overview()).friends, hasLength(1));
      expect(
        await ana.send('answer_friend_request', {'id': id, 'accept': true}),
        gone(),
      );
    });
  });

  // They need hundreds of requests. For the real server they are in supabase/tests.
  group('the limits of groups', () {
    late _Server server;
    late ContractWorld world;
    late ContractPerson ana;
    late ContractPerson ben;

    setUp(() async {
      server = _Server();
      world = ContractWorld()..server = server;
      ana = await server.newPerson();
      ben = await server.newPerson();
      await world.befriend(ana, ben);
    });

    test('500 for somebody who makes a new one, 400 for somebody whom a friend '
        'adds', () async {
      final bens = [for (var i = 1; i <= 400; i++) await world.newGroup(ben)];
      final trip = await world.newGroup(ana);
      final isTooMany = isRefused('too_many_groups');

      await expectLater(
        ana.send('save_group_member', trip.add(ben)),
        isTooMany,
      );
      await ben.send('delete_group', {'group_id': bens.first.id});
      expect(await ana.send('save_group_member', trip.add(ben)), ok(2));

      for (var i = 401; i <= 500; i++) {
        await world.newGroup(ben);
      }
      await expectLater(world.newGroup(ben), isTooMany);
    });

    test('500 people in one group, with those who left', () async {
      final trip = await world.newGroup(ana);
      Json tom(String id) => {
        'group_id': trip.id,
        'id': id,
        'placeholder_name': 'Tom',
      };
      late String last;
      for (var i = 2; i <= 500; i++) {
        last = const Uuid().v4();
        await ana.send('save_group_member', tom(last));
        await ana.send('remove_group_member', {
          'group_id': trip.id,
          'id': last,
        });
      }

      await expectLater(
        ana.send('save_group_member', tom(const Uuid().v4())),
        isRefused('group_full'),
      );
      expect(await ana.send('save_group_member', tom(last)), ok(1000));
    });

    test('100 friends added in one day', () async {
      final trip = await world.newGroup(ana);
      for (var i = 1; i <= 100; i++) {
        await ana.send('save_group_member', trip.add(ben));
        await ana.send('remove_group_member', trip.remove(ben));
      }

      await expectLater(
        ana.send('save_group_member', trip.add(ben)),
        hasReachedDailyLimit,
      );
    });
  });
}

class _Server implements ContractServer {
  final fake = FakeSyncServer();

  _Person personWith(String userId) => _Person(fake, userId);

  @override
  Future<ContractPerson> newPerson({String? email}) async {
    final person = personWith(const Uuid().v4());
    if (email != null) fake.setEmail(person.userId, email);
    return person;
  }

  @override
  Future<void> setStatus(String userId, String status) async =>
      fake.profileOf(userId)['status'] = status;

  @override
  Future<void> setWritesToday(String userId, int writes) async =>
      fake.writesToday[userId] = writes;

  @override
  Future<void> setEpoch(int epoch) async => fake.epoch = epoch;

  @override
  Future<void> forgetRequestsOf(String userId) async =>
      fake.forgetRequestsOf(userId);

  @override
  Future<void> deleteAccount(String userId) async => fake.deleteAccount(userId);
}

class _Person extends ContractPerson {
  _Person(this._server, this.userId) : api = _server.connect(userId);

  final FakeSyncServer _server;

  @override
  final String userId;

  @override
  final FakeSyncApi api;

  @override
  String get email => _server.emailOf(userId);

  @override
  Future<Json?> page(String groupId, {int? after, int? limit}) async =>
      _server.pageOf(userId, groupId, after: after, limit: limit);

  @override
  Future<void> signOut() async => api.signedIn = null;
}
