import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:uuid/uuid.dart';

import 'contract_world.dart';

/// Expenses: `save_expense`.
void expenseRules(ContractWorld world) {
  late ContractGroup trip;
  late String ana;
  late String ben;
  late String tom;

  /// The number of the group after [setUp].
  const start = 3;

  setUp(() async {
    trip = await world.newGroup(
      world.ana,
      friends: [world.ben],
      placeholders: ['Tom'],
    );
    ana = trip.of(world.ana);
    ben = trip.of(world.ben);
    tom = trip.placeholders.single;
  });

  Future<Json> saved() async => (await world.ben.read(trip.id)).expenses.single;

  List<Json> byMember(List<Json> rows) => rows
    ..sort(
      (a, b) =>
          (a['member_id']! as String).compareTo(b['member_id']! as String),
    );

  /// A dinner for 30.00, which Ana paid for herself and Ben.
  Json dinner({String? id}) =>
      trip.expense(id: id, paid: {ana: 3000}, owed: {ana: 1500, ben: 1500});

  Json itemized() => trip.expense(
    paid: {ana: 3000},
    owed: {ana: 1000, ben: 1500, tom: 500},
    method: 'itemized',
    items: [
      {
        'label': 'Fish',
        'amount_minor': 1800,
        'member_ids': [ben, ana],
      },
      {
        'label': 'Soup',
        'amount_minor': 900,
        'member_ids': [tom],
      },
    ],
  );

  test('an expense is stored with everything in it', () async {
    final payload = itemized();
    expect(await world.ana.send('save_expense', payload), ok(start + 1));

    expect(withoutTimes(await saved()), {
      'id': payload['id'],
      'description': 'Dinner',
      'total_minor': 3000,
      'currency': 'EUR',
      'split_method': 'itemized',
      'expense_date': '2026-12-20',
      'created_by': world.ana.userId,
      'updated_by': world.ana.userId,
      'deleted_at': null,
      'rev': start + 1,
      'payers': [
        {'member_id': ana, 'paid_minor': 3000},
      ],
      'splits': byMember([
        {'member_id': ana, 'owed_minor': 1000, 'weight': null},
        {'member_id': ben, 'owed_minor': 1500, 'weight': null},
        {'member_id': tom, 'owed_minor': 500, 'weight': null},
      ]),
      'items': [
        {
          'position': 1,
          'label': 'Fish',
          'amount_minor': 1800,
          'member_ids': [ana, ben]..sort(),
        },
        {
          'position': 2,
          'label': 'Soup',
          'amount_minor': 900,
          'member_ids': [tom],
        },
      ],
    });
  });

  test('every split method keeps its weights', () async {
    for (final (method, weights) in [
      ('equal', <String, int>{}),
      ('exact', <String, int>{}),
      ('percent', {ana: 10000, ben: 0}),
      ('percent', {ana: 3333, ben: 6667}),
      ('shares', {ana: 1000000, ben: 0}),
      ('adjustment', {ana: -1000000000000, ben: 3000}),
      ('adjustment', {ana: 1000000000000, ben: -999999997000}),
    ]) {
      final payload = trip.expense(
        paid: {ana: 2000, ben: 1000},
        owed: {ana: 3000, ben: 0},
        method: method,
        weights: weights,
      );
      await world.ana.send('save_expense', payload);

      final expense = (await world.ana.read(trip.id)).expenses
          .singleWhere((row) => row['id'] == payload['id']);
      expect(
        expense['splits'],
        byMember([
          {'member_id': ana, 'owed_minor': 3000, 'weight': weights[ana]},
          {'member_id': ben, 'owed_minor': 0, 'weight': weights[ben]},
        ]),
        reason: '$method $weights',
      );
      expect(expense['split_method'], method);
      expect(expense['items'], isEmpty);
    }
  });

  test('the largest amounts, lists and texts fit', () async {
    final largest = trip.expense(paid: {ana: 1000000000000, ben: 0});
    expect(
      await world.ana.send('save_expense', {
        ...largest,
        'description': '😀' * 200,
        'expense_date': '1900-01-01',
      }),
      ok(start + 1),
    );
    expect(
      await world.ana.send('save_expense', {
        ...itemized(),
        'expense_date': '2199-12-31',
        'items': [
          for (var i = 0; i < 100; i++)
            {
              'label': 'x' * 100,
              'amount_minor': i == 0 ? 1000000000000 : 1,
              'member_ids': [if (i == 0) ana, ben, tom],
            },
        ],
      }),
      ok(start + 2),
    );
  });

  test('an expense that does not fit is refused', () async {
    final good = dinner();
    final withItems = itemized();
    Json split(Object? member, Object? owed, Object? weight) => {
      'member_id': member,
      'owed_minor': owed,
      'weight': weight,
    };
    Json weighted(String method, Object? first, Object? second) => {
      ...good,
      'split_method': method,
      'splits': [split(ana, 1500, first), split(ben, 1500, second)],
    };
    Json withItem(Json item) => {
      ...withItems,
      'items': [
        (withItems['items']! as List<Json>).first,
        {...(withItems['items']! as List<Json>).last, ...item},
      ],
    };
    final hundredAndOne = [for (var i = 0; i < 101; i++) const Uuid().v4()];

    for (final wrong in <Json>[
      for (final key in good.keys)
        if (key != 'items') {...good}..remove(key),
      for (final key in good.keys) {...good, key: null},
      {...good, 'id': 'dinner'},
      {...good, 'id': const Uuid().v5(trip.id, 'dinner')},
      {...good, 'note': 'Fish'},
      {...good, 'deleted': 'no'},
      {...good, 'deleted': null},
      {...good, 'description': ''},
      {...good, 'description': 'x' * 201},
      {...good, 'description': 'Fish\nand chips'},
      {...good, 'total_minor': 0},
      {...good, 'total_minor': -3000},
      {...good, 'total_minor': 3000.5},
      {...good, 'total_minor': '3000'},
      {...good, 'total_minor': 1000000000001},
      {...good, 'currency': 'XTS'},
      {...good, 'split_method': 'half'},
      for (final day in [
        '2026-02-30',
        '2026-1-1',
        '20.12.2026',
        '2026-12-20T00:00:00Z',
        '1899-12-31',
        '2200-01-01',
        'today',
        'infinity',
        '٢٠٢٦-12-20',
      ])
        {...good, 'expense_date': day},
      {...good, 'payers': <Json>[]},
      {...good, 'payers': 'Ana'},
      {
        ...good,
        'payers': [null],
      },
      {
        ...good,
        'payers': [
          {'member_id': ana, 'paid_minor': 1500},
          {'member_id': ana, 'paid_minor': 1500},
        ],
      },
      {
        ...good,
        'payers': [
          {'member_id': ana, 'paid_minor': 4000},
          {'member_id': ben, 'paid_minor': -1000},
        ],
      },
      {
        ...good,
        'payers': [
          {'member_id': ana},
        ],
      },
      {
        ...good,
        'payers': [
          {'member_id': ana, 'paid_minor': 3000, 'name': 'Ana'},
        ],
      },
      {
        ...good,
        'payers': [
          {'member_id': 'ana', 'paid_minor': 3000},
        ],
      },
      {
        ...good,
        'payers': [
          for (final id in hundredAndOne) {'member_id': id, 'paid_minor': 1},
        ],
      },
      {...good, 'splits': <Json>[]},
      {
        ...good,
        'splits': [split(ana, 1500, null), split(ana, 1500, null)],
      },
      {
        ...good,
        'splits': [split(ana, 4000, null), split(ben, -1000, null)],
      },
      {
        ...good,
        'splits': [split(ana, 1500.5, null), split(ben, 1499.5, null)],
      },
      {
        ...good,
        'splits': [
          // The weight has to be there, also when it is null.
          {'member_id': ana, 'owed_minor': 3000},
        ],
      },
      {
        ...good,
        'splits': [for (final id in hundredAndOne) split(id, 1, null)],
      },
      weighted('equal', 1, 1),
      weighted('exact', 1500, null),
      weighted('percent', 5000, null),
      weighted('percent', 5000, 4999),
      weighted('percent', 10001, -1),
      weighted('percent', 5000.5, 4999.5),
      weighted('shares', 0, 0),
      weighted('shares', 1, -1),
      weighted('shares', 1, 1000001),
      weighted('shares', 1, null),
      weighted('adjustment', 3000, 1),
      weighted('adjustment', 0, null),
      weighted('adjustment', 0, -1000000000001),
      {...good, 'items': withItems['items']},
      {...good, 'split_method': 'itemized'},
      {...withItems}..remove('items'),
      {...withItems, 'items': <Json>[]},
      {
        ...withItems,
        'items': [
          for (var i = 0; i < 101; i++)
            {
              'label': 'Fish',
              'amount_minor': 1,
              'member_ids': [ana, ben, tom],
            },
        ],
      },
      withItem({'label': null}),
      withItem({'label': ''}),
      withItem({'label': 'x' * 101}),
      withItem({'amount_minor': 0}),
      withItem({'amount_minor': 1000000000001}),
      withItem({'position': 2}),
      withItem({'member_ids': <String>[]}),
      withItem({
        'member_ids': [tom, tom],
      }),
      withItem({
        'member_ids': ['tom'],
      }),
      // Everybody with an item needs a split, and the other way round.
      withItem({
        'member_ids': [ana],
      }),
      withItem({
        'member_ids': [tom, const Uuid().v4()],
      }),
      withItem({
        'member_ids': [const Uuid().v4()],
      }),
    ]) {
      await expectLater(
        world.ana.send('save_expense', wrong),
        isRefused('invalid_payload'),
        reason: '$wrong',
      );
    }
    expect(await world.ana.numberOf(trip.id), start);
  });

  test('the first thing that is wrong decides the answer', () async {
    final stranger = const Uuid().v4();
    final payload = {
      ...trip.expense(paid: {ana: 3000}, owed: {stranger: 1}, currency: 'USD'),
      'description': '',
    };
    Future<void> expectRefused(String key) =>
        expectLater(world.ana.send('save_expense', payload), isRefused(key));
    await world.ana.send('remove_group_member', {
      'group_id': trip.id,
      'id': tom,
    });

    await expectRefused('invalid_payload');
    payload['description'] = 'Dinner';
    await expectRefused('currency_mismatch');
    payload['currency'] = 'EUR';
    await expectRefused('member_not_found');
    payload['splits'] = [
      {'member_id': tom, 'owed_minor': 1, 'weight': null},
    ];
    await expectRefused('member_left');
    payload['splits'] = [
      {'member_id': ben, 'owed_minor': 1, 'weight': null},
    ];
    await expectRefused('sums_do_not_match');
    payload['splits'] = [
      {'member_id': ben, 'owed_minor': 3000, 'weight': null},
    ];
    payload['payers'] = [
      {'member_id': ana, 'paid_minor': 2999},
    ];
    await expectRefused('sums_do_not_match');
    payload['payers'] = [
      {'member_id': ana, 'paid_minor': 3000},
    ];
    expect(await world.ana.send('save_expense', payload), ok(start + 2));
  });

  test('an edit changes what it names', () async {
    final payload = itemized();
    final names = {'id': payload['id'], 'group_id': trip.id};
    await world.ana.send('save_expense', payload);
    final before = await saved();

    expect(
      await world.ben.send('save_expense', {
        ...names,
        'description': ' Lunch ',
        'deleted': false,
      }),
      ok(start + 2),
    );
    expect(withoutTimes(await saved()), {
      ...withoutTimes(before),
      'description': 'Lunch',
      'updated_by': world.ben.userId,
      'rev': start + 2,
    });

    // The new total does not fit to the old shares.
    await expectLater(
      world.ben.send('save_expense', {...names, 'total_minor': 4000}),
      isRefused('sums_do_not_match'),
    );
    // With another method the items go away by themselves.
    expect(
      await world.ben.send('save_expense', {...names, 'split_method': 'exact'}),
      ok(start + 3),
    );
    expect(
      await saved(),
      allOf(
        containsPair('items', isEmpty),
        containsPair('splits', before['splits']),
      ),
    );
    await expectLater(
      world.ben.send('save_expense', {...names, 'split_method': 'itemized'}),
      isRefused('invalid_payload'),
    );
  });

  test('of two people who edit an expense, the last one to arrive replaces it '
      'completely', () async {
    final payload = dinner();
    await world.ana.send('save_expense', payload);

    await world.ana.send('save_expense', {
      ...trip.expense(id: payload['id']! as String, paid: {tom: 500}),
      'description': 'From Ana',
    });
    await world.ben.send('save_expense', {
      ...trip.expense(id: payload['id']! as String, paid: {ben: 700}),
      'expense_date': '2026-12-22',
    });

    expect(
      await saved(),
      allOf([
        containsPair('description', 'Dinner'),
        containsPair('total_minor', 700),
        containsPair('expense_date', '2026-12-22'),
        containsPair('created_by', world.ana.userId),
        containsPair('updated_by', world.ben.userId),
        containsPair('rev', start + 3),
        containsPair('payers', [
          {'member_id': ben, 'paid_minor': 700},
        ]),
        containsPair('splits', [
          {'member_id': ben, 'owed_minor': 700, 'weight': null},
        ]),
      ]),
    );
  });

  test(
    'a deleted expense stays as it was, and nobody brings it back',
    () async {
      final payload = dinner();
      await world.ana.send('save_expense', payload);
      final before = withoutTimes(await saved());

      expect(
        await world.ben.send('save_expense', {
          'id': payload['id'],
          'group_id': trip.id,
          'deleted': true,
          // A deletion carries the whole expense. Nobody looks at it.
          'description': 7,
          'total_minor': 1,
        }),
        ok(start + 2),
      );

      expect(withoutTimes(await saved()), {
        ...before,
        'updated_by': world.ben.userId,
        'deleted_at': isA<String>(),
        'rev': start + 2,
      });
      await world.ana.send('save_group', {'id': trip.id, 'name': 'Porto'});
      for (final late in [
        payload,
        {...payload, 'deleted': true},
        {...payload, 'description': null},
      ]) {
        expect(await world.ana.send('save_expense', late), gone(start + 2));
      }
      expect(await world.ana.numberOf(trip.id), start + 3);
    },
  );

  test('a deletion that arrives before the first save counts', () async {
    final payload = dinner();
    final first = world.ana.request('save_expense', payload);

    expect(
      await world.ana.send('save_expense', {...payload, 'deleted': true}),
      ok(start + 1),
    );

    expect(await world.ana.resend(first), stale(start + 1));
    expect(await world.ben.send('save_expense', payload), gone(start + 1));
    expect(
      await saved(),
      allOf(
        containsPair('deleted_at', isA<String>()),
        containsPair('payers', payload['payers']),
        containsPair('created_by', world.ana.userId),
      ),
    );
  });

  test('a new expense that is deleted already may have an old currency and '
      'people who left, but the rest has to fit', () async {
    await world.ana.send('remove_group_member', {
      'group_id': trip.id,
      'id': tom,
    });
    Json deleted(Json values) => {
      ...trip.expense(paid: {tom: 900}, currency: 'USD'),
      'deleted': true,
      ...values,
    };

    expect(await world.ana.send('save_expense', deleted({})), ok(start + 2));

    for (final (values, key) in [
      ({'description': ''}, 'invalid_payload'),
      ({'total_minor': 800}, 'sums_do_not_match'),
      (
        {
          'payers': [
            {'member_id': const Uuid().v4(), 'paid_minor': 900},
          ],
        },
        'member_not_found',
      ),
    ]) {
      await expectLater(
        world.ana.send('save_expense', deleted(values)),
        isRefused(key),
      );
    }
  });

  test('a save that is repeated after 90 days counts as a new one', () async {
    final payload = dinner();
    final first = world.ana.request('save_expense', payload);
    await world.ana.resend(first);
    await world.ben.send('save_expense', {...payload, 'description': 'Lunch'});
    await world.server.forgetRequestsOf(world.ana.userId);

    expect(await world.ana.resend(first), ok(start + 3));
    expect(await saved(), containsPair('description', 'Dinner'));

    await world.ben.send('save_expense', {...payload, 'deleted': true});
    await world.server.forgetRequestsOf(world.ana.userId);
    expect(await world.ana.resend(first), gone(start + 4));
  });

  test('an expense that waited while the currency changed is refused, until '
      'it is saved in the new one', () async {
    final waiting = dinner();
    await world.ana.send('save_group', {
      'id': trip.id,
      'default_currency': 'INR',
    });

    await expectLater(
      world.ben.send('save_expense', waiting),
      isRefused('currency_mismatch'),
    );
    expect(
      await world.ben.send('save_expense', {...waiting, 'currency': 'INR'}),
      ok(start + 2),
    );
  });

  test('the id of an expense in another group is refused', () async {
    final payload = dinner();
    await world.ana.send('save_expense', payload);
    final other = await world.newGroup(world.ana);

    for (final deleted in [false, true]) {
      await expectLater(
        world.ana.send('save_expense', {
          ...other.expense(
            id: payload['id']! as String,
            paid: {other.of(world.ana): 100},
          ),
          'deleted': deleted,
        }),
        isRefused('invalid_payload'),
      );
    }
    expect(await saved(), containsPair('deleted_at', null));
  });

  test('a member of another group is not found', () async {
    final other = await world.newGroup(world.ana);
    await expectLater(
      world.ana.send(
        'save_expense',
        trip.expense(paid: {other.of(world.ana): 100}),
      ),
      isRefused('member_not_found'),
    );
  });

  test(
    'the amounts of an expense stay while somebody in it has left',
    () async {
      // The shares are not sorted, to see that their order does not matter.
      final payload = trip.expense(
        paid: {ana: 1000, tom: 500},
        owed: {tom: 500, ben: 500, ana: 500},
      );
      final names = {'id': payload['id'], 'group_id': trip.id};
      final removeTom = {'group_id': trip.id, 'id': tom};
      await world.ana.send('save_expense', payload);
      await world.ana.send('remove_group_member', removeTom);

      expect(
        await world.ben.send('save_expense', {
          ...payload,
          'description': 'Lunch',
          'expense_date': '2026-12-19',
          'payers': (payload['payers']! as List<Json>).reversed.toList(),
          'splits': (payload['splits']! as List<Json>).reversed.toList(),
        }),
        ok(start + 3),
      );

      for (final change in <Json>[
        {'split_method': 'equal'},
        {
          'payers': [
            {'member_id': ana, 'paid_minor': 1500},
          ],
        },
        {
          'splits': [
            {'member_id': ben, 'owed_minor': 1000, 'weight': null},
            {'member_id': tom, 'owed_minor': 500, 'weight': null},
          ],
        },
        {
          // The one who left is not even in it any more.
          'payers': [
            {'member_id': ana, 'paid_minor': 1500},
          ],
          'splits': [
            {'member_id': ben, 'owed_minor': 1500, 'weight': null},
          ],
        },
        {'deleted': true},
      ]) {
        await expectLater(
          world.ben.send('save_expense', {...names, ...change}),
          isRefused('member_left'),
          reason: '$change',
        );
      }
      // Neither can they come into another expense, new or old.
      final other = dinner();
      await world.ana.send('save_expense', other);
      for (final id in [null, other['id']! as String]) {
        await expectLater(
          world.ana.send(
            'save_expense',
            trip.expense(id: id, paid: {ana: 100}, owed: {tom: 100}),
          ),
          isRefused('member_left'),
        );
      }

      // The way out: add them again.
      await world.ana.send('save_group_member', {
        ...removeTom,
        'placeholder_name': 'Tom',
      });
      expect(
        await world.ben.send('save_expense', {...names, 'deleted': true}),
        ok(start + 6),
      );
    },
  );

  test('the items of an expense stay while somebody in it has left', () async {
    Json item(String label, int amount, String member) => {
      'label': label,
      'amount_minor': amount,
      'member_ids': [member],
    };
    final receipt = trip.expense(
      paid: {ana: 1000, tom: 500},
      method: 'itemized',
      items: [item('Fish', 1000, ana), item('Soup', 500, tom)],
    );
    await world.ana.send('save_expense', receipt);
    await world.ana.send('remove_group_member', {
      'group_id': trip.id,
      'id': tom,
    });

    for (final items in [
      [item('Fish', 900, ana), item('Soup', 500, tom)],
      [item('Fish', 1000, ana), item('Salad', 500, tom)],
      [item('Soup', 500, tom), item('Fish', 1000, ana)],
      [item('Fish', 1000, tom), item('Soup', 500, ana)],
    ]) {
      await expectLater(
        world.ana.send('save_expense', {...receipt, 'items': items}),
        isRefused('member_left'),
        reason: '$items',
      );
    }
    expect(
      await world.ana.send('save_expense', {
        ...receipt,
        'description': 'Lunch',
        'items': [item(' Fish ', 1000, ana), item('Soup', 500, tom)],
      }),
      ok(start + 3),
    );
  });

  test('100 people can share an expense, and a large one counts as several '
      'writes', () async {
    final group = await world.newGroup(
      world.ana,
      placeholders: [for (var i = 2; i <= 100; i++) 'Person $i'],
    );
    final everybody = [group.of(world.ana), ...group.placeholders];
    final large = group.expense(
      paid: {for (final person in everybody) person: 100},
      method: 'itemized',
      items: [
        for (final person in everybody)
          {
            'label': 'Fish',
            'amount_minor': 100,
            'member_ids': [person],
          },
      ],
    );
    final small = group.expense(
      paid: {everybody.first: 30},
      owed: {for (final person in everybody.take(30)) person: 1},
    );
    final names = {'id': large['id'], 'group_id': group.id};
    Future<void> setWrites(int writes) =>
        world.server.setWritesToday(world.ana.userId, writes);
    addTearDown(() => setWrites(0));

    await setWrites(1999);
    await expectLater(
      world.ana.send('save_expense', large),
      hasReachedDailyLimit,
    );
    expect(await world.ana.send('save_expense', small), ok(101));
    // The exact number depends on the way in which the server stores it.
    await setWrites(1980);
    expect(await world.ana.send('save_expense', large), ok(102));

    // Every edit writes the whole expense again. A deletion does not.
    await setWrites(1999);
    await expectLater(
      world.ana.send('save_expense', {...names, 'description': 'Lunch'}),
      hasReachedDailyLimit,
    );
    expect(
      await world.ana.send('save_expense', {...names, 'deleted': true}),
      ok(103),
    );
    final saved = (await world.ana.read(group.id)).expenses.last;
    expect(saved['description'], 'Dinner');
    expect(saved['splits'], hasLength(100));
  });
}
