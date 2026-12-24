import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:uuid/uuid.dart';

import 'contract_world.dart';

/// Payments and their undo: `add_settlement`.
void paymentRules(ContractWorld world) {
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

  Future<List<Json>> saved() async =>
      (await world.ana.read(trip.id)).settlements;

  test('a payment is stored, also between two other people and for more than '
      'the debt', () async {
    final payment = {
      ...trip.payment(from: tom, to: ben, amount: 1000000000000),
      'method': 'upi',
      'note': ' For the fish ',
    };
    expect(await world.ana.send('add_settlement', payment), ok(start + 1));

    expect(withoutTimes((await saved()).single), {
      'id': payment['id'],
      'from_member': tom,
      'to_member': ben,
      'amount_minor': 1000000000000,
      'currency': 'EUR',
      'method': 'upi',
      'note': 'For the fish',
      'settled_on': '2026-12-21',
      'reverses_id': null,
      'created_by': world.ana.userId,
      'rev': start + 1,
    });

    final withoutNote = trip.payment(from: ben, to: ana)..remove('note');
    expect(await world.ben.send('add_settlement', withoutNote), ok(start + 2));
    expect((await saved()).last, containsPair('note', null));
  });

  test('a payment that does not fit is refused', () async {
    final good = trip.payment(from: ben, to: ana);
    for (final wrong in <Json>[
      for (final key in good.keys)
        if (key != 'note') ...[
          {...good}..remove(key),
          {...good, key: null},
        ],
      {...good, 'id': const Uuid().v5(trip.id, 'payment')},
      {...good, 'to_member': ben},
      {...good, 'from_member': 'ben'},
      {...good, 'amount_minor': 0},
      {...good, 'amount_minor': -1},
      {...good, 'amount_minor': 1.5},
      {...good, 'amount_minor': 1000000000001},
      {...good, 'amount_minor': '1500'},
      {...good, 'currency': 'XTS'},
      {...good, 'method': 'gold'},
      {...good, 'note': ''},
      {...good, 'note': 'x' * 201},
      {...good, 'note': 'Fish\tand chips'},
      {...good, 'settled_on': '2026-02-30'},
      {...good, 'settled_on': 'now'},
      {...good, 'deleted': true},
      // Only an undo names another payment, and nothing else.
      {...good, 'reverses_id': null},
      {...good, 'reverses_id': const Uuid().v4()},
    ]) {
      await expectLater(
        world.ana.send('add_settlement', wrong),
        isRefused('invalid_payload'),
        reason: '$wrong',
      );
    }
    expect(await saved(), isEmpty);
  });

  test('the first thing that is wrong decides the answer', () async {
    await world.ana.send('remove_group_member', {
      'group_id': trip.id,
      'id': tom,
    });
    for (final (payment, key) in [
      (
        trip.payment(from: ben, to: const Uuid().v4(), currency: 'USD'),
        'currency_mismatch',
      ),
      (trip.payment(from: tom, to: const Uuid().v4()), 'member_not_found'),
      (trip.payment(from: tom, to: ana), 'member_left'),
      (trip.payment(from: ana, to: tom), 'member_left'),
    ]) {
      await expectLater(
        world.ana.send('add_settlement', payment),
        isRefused(key),
      );
    }
  });

  test(
    'a payment that is repeated after 90 days is no second payment',
    () async {
      final payment = trip.payment(from: ben, to: ana);
      final request = world.ben.request('add_settlement', payment);
      expect(await world.ben.resend(request), ok(start + 1));
      await world.ana.send('save_group', {'id': trip.id, 'name': 'Porto'});
      await world.server.forgetRequestsOf(world.ben.userId);

      expect(await world.ben.resend(request), ok(start + 1));
      // Whatever else is in it.
      expect(
        await world.ana.send('add_settlement', {
          ...payment,
          'amount_minor': 'a lot',
        }),
        ok(start + 1),
      );

      expect((await saved()).single, containsPair('amount_minor', 1500));
      expect(await world.ana.numberOf(trip.id), start + 2);
    },
  );

  test('the id of a payment in another group is refused', () async {
    final payment = trip.payment(from: ben, to: ana);
    await world.ana.send('add_settlement', payment);
    final other = await world.newGroup(world.ana, friends: [world.ben]);

    await expectLater(
      world.ana.send(
        'add_settlement',
        other.payment(
          id: payment['id']! as String,
          from: other.of(world.ben),
          to: other.of(world.ana),
        ),
      ),
      isRefused('invalid_payload'),
    );
    await expectLater(
      world.ana.send('add_settlement', other.undo(payment['id']! as String)),
      isRefused('payment_not_found'),
    );
  });

  test('two phones that undo a payment make one row', () async {
    final payment = {
      ...trip.payment(from: ben, to: ana),
      'method': 'bank',
      'note': 'Dinner',
      'settled_on': '2025-01-31',
    };
    final id = payment['id']! as String;
    await world.ben.send('add_settlement', payment);

    final [first, second] = await Future.wait([
      world.ana.send('add_settlement', trip.undo(id)),
      world.ben.send('add_settlement', trip.undo(id)),
    ]);
    expect((first, second), (ok(start + 2), ok(start + 2)));

    expect(await world.ana.numberOf(trip.id), start + 2);
    expect(withoutTimes((await saved()).last), {
      'id': const Uuid().v5(id, 'reversal'),
      'from_member': ana,
      'to_member': ben,
      'amount_minor': 1500,
      'currency': 'EUR',
      'method': 'bank',
      'note': null,
      'settled_on': '2025-01-31',
      'reverses_id': id,
      'created_by': isIn([world.ana.userId, world.ben.userId]),
      'rev': start + 2,
    });
    expect(netsIn(await world.ana.read(trip.id)).values, everyElement(0));
  });

  test('an undo that arrives before its payment can be sent again', () async {
    final payment = trip.payment(from: ben, to: ana);
    final undo = world.ana.request(
      'add_settlement',
      trip.undo(payment['id']! as String),
    );
    await expectLater(world.ana.resend(undo), isRefused('payment_not_found'));

    await world.ben.send('add_settlement', payment);

    expect(await world.ana.resend(undo), ok(start + 2));
  });

  test('an undo that does not fit is refused', () async {
    final payment = trip.payment(from: ben, to: ana);
    final id = payment['id']! as String;
    await world.ben.send('add_settlement', payment);
    final undo = trip.undo(id);
    for (final wrong in <Json>[
      {...undo, 'id': const Uuid().v4()},
      {...undo, 'id': const Uuid().v5(id, 'undo')},
      {...undo, 'note': null},
      {...undo, 'amount_minor': 1500},
      {...undo, 'reverses_id': 'the last one'},
    ]) {
      await expectLater(
        world.ana.send('add_settlement', wrong),
        isRefused('invalid_payload'),
        reason: '$wrong',
      );
    }

    await world.ana.send('add_settlement', undo);
    await expectLater(
      world.ana.send('add_settlement', trip.undo(undo['id']! as String)),
      isRefused('invalid_payload'),
      reason: 'Nobody can undo an undo',
    );
  });

  test('nothing is paid or undone with somebody who has left', () async {
    await world.ana.send(
      'save_expense',
      trip.expense(paid: {ana: 1500}, owed: {tom: 1500}),
    );
    final payment = trip.payment(from: tom, to: ana);
    await world.ana.send('add_settlement', payment);
    final removeTom = {'group_id': trip.id, 'id': tom};
    await world.ana.send('remove_group_member', removeTom);
    final undo = trip.undo(payment['id']! as String);

    await expectLater(
      world.ana.send('add_settlement', undo),
      isRefused('member_left'),
    );
    // The payment itself has arrived. Repeating it changes nothing.
    expect(await world.ben.send('add_settlement', payment), ok(start + 2));

    await world.ana.send('save_group_member', {
      ...removeTom,
      'placeholder_name': 'Tom',
    });
    expect(await world.ana.send('add_settlement', undo), ok(start + 5));
  });
}
