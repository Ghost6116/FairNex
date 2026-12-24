import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:uuid/uuid.dart';

import 'contract_world.dart';
import 'worked_example.dart';

/// Tells the worked example of the contract, with [ana] and [ben] as its people. They are friends already.
Future<void> tellWorkedExample(
  WorkedExample example,
  ContractPerson ana,
  ContractPerson ben,
) async {
  Future<Map<String, int>> nets() async =>
      netsIn(await ben.read(example.group));
  Map<String, int> anaIsOwed(int amount) => {
    example.anaAsMember: amount,
    example.benAsMember: -amount,
  };

  expect(await ana.send('save_group', example.makeGroup), ok(1));
  expect(await ana.send('save_group_member', example.addBen), ok(2));
  expect(await ana.send('save_expense', example.dinner), ok(3));
  expect(await nets(), anaIsOwed(1500));
  expect(await ben.send('add_settlement', example.payBack), ok(4));
  expect(await nets(), anaIsOwed(0));
  expect(await ana.send('add_settlement', example.undoPayment), ok(5));
  expect(await ben.send('add_settlement', example.undoPayment), ok(5));
  expect(await nets(), anaIsOwed(1500));

  Json comparable(Json page) => {
    ...page,
    'group': withoutTimes(page['group']! as Json),
    for (final list in ['expenses', 'settlements'])
      list: [
        for (final row in (page[list]! as List).cast<Json>()) withoutTimes(row),
      ],
  };
  final page = (await ben.page(example.group))!;
  expect(comparable(page), comparable(example.page));

  final first = (await ben.page(example.group, limit: 2))!;
  expect(comparable(first), {
    ...comparable(example.page),
    'settlements': [(comparable(example.page)['settlements']! as List).first],
    'next_after': 4,
    'has_more': true,
  });
}

/// Reading: `sync_group` and `sync_overview`. And the steps that every function for writing takes.
void readingRules(ContractWorld world) {
  test('the worked example of the contract', () async {
    final eve = await world.server.newPerson();
    final fay = await world.server.newPerson();
    await eve.send('save_profile', {'display_name': 'Ana Silva'});
    await fay.send('save_profile', {'display_name': 'Ben Roth'});
    await world.befriend(eve, fay);

    final example = WorkedExample.between(eve.userId, fay.userId);
    await tellWorkedExample(example, eve, fay);

    expect((await eve.api.overview()).groups, {
      example.group: 5,
      example.hiddenGroup: 1,
    });
  });

  test('pages bring every change once, in the order of the numbers', () async {
    final trip = await world.newGroup(world.ana, friends: [world.ben]);
    final ana = trip.of(world.ana);
    final ben = trip.of(world.ben);
    final rows = <Json>[
      for (var i = 1; i <= 3; i++) ...[
        trip.expense(paid: {ana: i}),
        trip.payment(from: ben, to: ana, amount: i),
      ],
    ];
    for (final row in rows) {
      final isExpense = row.containsKey('payers');
      await world.ana.send(isExpense ? 'save_expense' : 'add_settlement', row);
    }
    // The numbers are now 3 to 8.
    List<int> numbersIn(Json page) => [
      for (final list in ['expenses', 'settlements'])
        for (final row in (page[list]! as List).cast<Json>())
          row['rev']! as int,
    ]..sort();

    /// The numbers of the changes in a page, `next_after` and `has_more`.
    Future<List<Object?>> page(int? after, int limit) async {
      final page = (await world.ben.page(trip.id, after: after, limit: limit))!;
      expect((page['group']! as Json)['id'], trip.id);
      expect(page['members'], hasLength(2), reason: 'With every page');
      return [numbersIn(page), page['next_after'], page['has_more']];
    }

    expect(await page(0, 4), [
      [3, 4, 5, 6],
      6,
      true,
    ]);
    expect(await page(6, 4), [
      [7, 8],
      8,
      false,
    ]);
    expect(await page(0, 6), [
      [3, 4, 5, 6, 7, 8],
      8,
      false,
    ]);
    expect(await page(8, 4), [isEmpty, 8, false]);
    expect(await page(99, 4), [isEmpty, 8, false]);
    // What is not a sensible question counts as the nearest one.
    expect(await page(null, 1), [
      [3],
      3,
      true,
    ]);
    expect(await page(-5, 0), [
      [3],
      3,
      true,
    ]);

    // A row that changes between two pages comes again.
    await world.ana.send('save_expense', {
      'id': rows.first['id'],
      'group_id': trip.id,
      'deleted': true,
    });
    expect(await page(6, 4), [
      [7, 8, 9],
      9,
      false,
    ]);
    expect(await page(0, 2), [
      [4, 5],
      5,
      true,
    ]);
    // With a change of the group alone, there is nothing to load but the group.
    await world.ana.send('save_group', {'id': trip.id, 'name': 'Porto'});
    expect(await page(9, 4), [isEmpty, 10, false]);
    expect(await page(6, 3), [
      [7, 8, 9],
      10,
      false,
    ]);
  });

  test('a page has at most 100 changes, whoever asks for more', () async {
    final trip = await world.newGroup(world.ana, friends: [world.ben]);
    final ana = trip.of(world.ana);
    final ben = trip.of(world.ben);
    for (var i = 1; i <= 101; i++) {
      await world.ana.send('add_settlement', trip.payment(from: ben, to: ana));
    }

    for (final limit in [null, 100, 500]) {
      final page = (await world.ana.page(trip.id, limit: limit))!;
      expect(page['settlements'], hasLength(100), reason: '$limit');
      expect((page['next_after'], page['has_more']), (102, true));
    }
  });

  test('an account that is not active gets nothing but its profile', () async {
    final eve = await world.newPerson('Eve');
    await world.befriend(eve, world.dan);
    final trip = await world.newGroup(eve, friends: [world.dan]);
    await eve.send('request_friend', {'email': world.cleo.email});
    await world.server.setStatus(eve.userId, 'disabled');

    final overview = await eve.api.overview();

    expect(overview.me, containsPair('status', 'disabled'));
    expect(overview.groups, isEmpty);
    expect(overview.friends, isEmpty);
    expect(overview.outgoingRequests, isEmpty);
    expect(overview.incomingRequests, isEmpty);
    expect(await eve.api.group(trip.id, after: 0), null);
    for (final (function, payload) in [
      ('save_group', {'id': trip.id, 'name': 'Porto'}),
      ('request_friend', {'email': world.ana.email}),
    ]) {
      await expectLater(
        eve.send(function, payload),
        hasAccountDisabled,
        reason: function,
      );
    }

    // Nothing changes for the others: the account can come back.
    expect(
      await world.dan.memberIn(trip.id, trip.of(eve)),
      allOf(
        containsPair('name', 'Eve'),
        containsPair('role', 'owner'),
        containsPair('rev', 1),
      ),
    );

    await world.server.setStatus(eve.userId, 'active');
    expect(await eve.numberOf(trip.id), 2);
  });

  group('every function', () {
    late ContractGroup trip;
    late String friendship;
    late ContractPerson eve;

    /// A request that works, for every function with a counter, in an order in which all of them work.
    late List<(String, Json)> requests;

    setUp(() async {
      eve = await world.newPerson('Eve');
      await eve.send('request_friend', {'email': world.ana.email});
      friendship = await world.requestFrom(eve, world.ana);
      trip = await world.newGroup(world.ana, friends: [world.ben]);
      final ana = trip.of(world.ana);
      final ben = trip.of(world.ben);
      requests = [
        ('save_profile', {'display_name': 'Ana Silva'}),
        ('answer_friend_request', {'id': friendship, 'accept': true}),
        ('remove_friend', {'id': friendship}),
        ('save_group', {'id': trip.id, 'name': 'Porto'}),
        (
          'save_group_member',
          {
            'group_id': trip.id,
            'id': const Uuid().v4(),
            'placeholder_name': 'Tom',
          },
        ),
        ('save_expense', trip.expense(paid: {ana: 100})),
        ('add_settlement', trip.payment(from: ana, to: ben)),
        ('add_settlement', trip.payment(from: ben, to: ana)),
        ('remove_group_member', trip.remove(world.ben)),
        ('delete_group', {'group_id': trip.id}),
      ];
    });

    test('refuses a key that it does not know, and a refused request leaves '
        'nothing behind', () async {
      for (final (function, payload) in requests) {
        final request = world.ana.request(function, {...payload, 'eve': 1});
        await expectLater(
          world.ana.resend(request),
          isRefused('invalid_payload'),
          reason: function,
        );

        // The same operation id and a lower number: both are as if nothing had arrived.
        final (result, _) = await world.ana.send(
          function,
          payload,
          opId: request.opId,
          seq: request.seq - 1,
        );
        expect(result, SyncResult.ok, reason: function);
      }
    });

    test('gives a repeated request the same answer, whatever happened '
        'since', () async {
      final sent = <(SyncRequest, Answer)>[];
      for (final (function, payload) in requests) {
        final request = world.ana.request(function, payload);
        sent.add((request, await world.ana.resend(request)));
      }

      for (final (request, answer) in sent) {
        expect(
          await world.ana.resend(request),
          answer,
          reason: request.function,
        );
      }
    });

    test('ignores what arrives late, whatever is in it', () async {
      final lateSeq = world.ana.lastSeq++;
      final lateDevice = const Uuid().v4();
      for (final (function, payload) in requests.take(8)) {
        // Another device counts on its own.
        await world.ana.send(function, payload, deviceId: lateDevice, seq: 0);
        final repeated = await world.ana.api.save(
          world.ana.request(function, payload),
        );
        final rev = repeated.rev;

        final keys = {
          for (final key in ['id', 'group_id'])
            if (payload.containsKey(key)) key: payload[key],
        };
        expect(
          await world.ana.send(function, {...keys, 'eve': 1}, seq: lateSeq),
          stale(rev),
          reason: function,
        );
      }
    });
  });
}
