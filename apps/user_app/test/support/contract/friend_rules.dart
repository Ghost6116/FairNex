import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:uuid/uuid.dart';

import 'contract_world.dart';

/// Friends and their hidden groups: `request_friend`, `answer_friend_request`, `remove_friend`. And what
/// stays of somebody who deletes the account.
void friendRules(ContractWorld world) {
  Future<Answer> ask(ContractPerson asking, String email) =>
      asking.send('request_friend', {'email': email});

  Future<Answer> answer(
    ContractPerson person,
    String id, {
    required bool accept,
  }) => person.send('answer_friend_request', {'id': id, 'accept': accept});

  Future<Answer> remove(ContractPerson person, String id) =>
      person.send('remove_friend', {'id': id});

  Future<List<Object?>> friendsOf(ContractPerson person) async => [
    for (final friend in (await person.api.overview()).friends)
      friend['user_id'],
  ];

  Future<List<Object?>> requestsTo(ContractPerson person) async => [
    for (final request in (await person.api.overview()).incomingRequests)
      request['user_id'],
  ];

  Future<List<Object?>> askedBy(ContractPerson person) async => [
    for (final request in (await person.api.overview()).outgoingRequests)
      request['email'],
  ];

  String hiddenGroupOf(ContractPerson one, ContractPerson other) {
    final [first, second] = [one.userId, other.userId]..sort();
    return const Uuid().v5(first, second);
  }

  test('a request reaches the person with the address, and "Accept" makes '
      'them friends', () async {
    final eve = await world.newPerson('Eve');
    final fay = await world.newPerson('Fay');
    await eve.send('save_profile', {'default_currency': 'INR'});
    await fay.send('save_profile', {'default_currency': 'USD'});

    expect(await ask(eve, '  ${fay.email.toUpperCase()} '), ok());
    final [outgoing] = (await eve.api.overview()).outgoingRequests;
    final [incoming] = (await fay.api.overview()).incomingRequests;
    final id = outgoing['id']! as String;
    expect(withoutTimes(outgoing), {'id': id, 'email': fay.email});
    expect(withoutTimes(incoming), {
      'id': id,
      'user_id': eve.userId,
      'name': 'Eve',
      'avatar_path': null,
    });
    expect(outgoing['created_at'], incoming['created_at']);

    expect(await answer(fay, id, accept: true), ok());

    final hidden = ContractGroup(hiddenGroupOf(eve, fay));
    for (final (person, friend, name) in [
      (eve, fay, 'Fay'),
      (fay, eve, 'Eve'),
    ]) {
      final overview = await person.api.overview();
      expect(overview.outgoingRequests, isEmpty);
      expect(overview.incomingRequests, isEmpty);
      expect(overview.friends, [
        {
          'id': id,
          'user_id': friend.userId,
          'name': name,
          'avatar_path': null,
          'direct_group_id': hidden.id,
        },
      ]);
      expect(overview.groups, {hidden.id: 1});
    }
    final page = await eve.read(hidden.id);
    expect(withoutTimes(page.group), {
      'id': hidden.id,
      'name': null,
      'type': 'direct',
      // That of the person who asked.
      'default_currency': 'INR',
      'simplify_debts': false,
      'created_by': fay.userId,
      'rev': 1,
    });
    expect(
      {
        for (final member in page.members)
          member['id']: (member['role'], member['rev']),
      },
      {hidden.of(eve): ('member', 1), hidden.of(fay): ('member', 1)},
    );
    expect(await answer(fay, id, accept: true), gone());
  });

  test('a request that does not fit is refused', () async {
    final eve = await world.newPerson('Eve');
    for (final wrong in <Json>[
      {},
      {'email': null},
      {'email': 7},
      {'email': ''},
      {'email': 'lena'},
      {'email': 'lena@home@example.com'},
      {'email': 'le na@example.com'},
      {'email': '${'x' * 243}@example.com'},
      {'email': eve.email},
      {'email': ' ${eve.email.toUpperCase()}'},
      {'email': 'lena@example.com', 'name': 'Lena'},
    ]) {
      await expectLater(
        eve.send('request_friend', wrong),
        isRefused('invalid_payload'),
        reason: '$wrong',
      );
    }
    expect(await askedBy(eve), isEmpty);
    expect(await ask(eve, '${'x' * 242}@example.com'), ok());
  });

  test(
    'nobody learns from a request whether an address has an account',
    () async {
      final eve = await world.newPerson('Eve');
      final fay = await world.newPerson('Fay');
      final free = 'nobody-${const Uuid().v4()}@example.com';

      // Asking again changes nothing.
      expect(await ask(eve, fay.email), ok());
      expect(await ask(eve, free), ok());
      expect(await ask(eve, fay.email), ok());
      expect(await requestsTo(fay), [eve.userId]);
      final before = (await eve.api.overview()).outgoingRequests;
      expect(before, hasLength(2));

      final id = await world.requestFrom(eve, fay);
      expect(await answer(fay, id, accept: false), ok());
      expect(await requestsTo(fay), isEmpty);
      expect(
        (await eve.api.overview()).outgoingRequests,
        unorderedEquals(before),
      );

      // Whoever was declined is never seen again.
      expect(await remove(eve, id), ok());
      expect(await ask(eve, fay.email), ok());
      expect(await requestsTo(fay), isEmpty);
      expect(await askedBy(eve), unorderedEquals([fay.email, free]));

      // The way back: the person who declined asks them.
      final friendship = await world.befriend(fay, eve);
      expect(await friendsOf(fay), [eve.userId]);
      expect(await askedBy(eve), unorderedEquals([fay.email, free]));

      // From then on, it is as if nobody had ever been declined.
      await remove(eve, friendship);
      await ask(eve, fay.email);
      expect(await requestsTo(fay), [eve.userId]);
    },
  );

  test('a declined request can still be accepted on another phone', () async {
    final eve = await world.newPerson('Eve');
    final fay = await world.newPerson('Fay');
    await ask(eve, fay.email);
    final id = await world.requestFrom(eve, fay);
    await answer(fay, id, accept: false);
    await answer(fay, id, accept: false);

    expect(await answer(fay, id, accept: true), ok());

    expect(await friendsOf(eve), [fay.userId]);
    // Without a currency in both profiles it is the euro.
    expect(
      (await eve.read(hiddenGroupOf(eve, fay))).group,
      containsPair('default_currency', 'EUR'),
    );

    // The old answer is forgotten.
    await remove(eve, id);
    await ask(eve, fay.email);
    expect(await requestsTo(fay), [eve.userId]);
  });

  test('when two people ask each other, the first "Accept" counts for '
      'both', () async {
    final eve = await world.newPerson('Eve');
    final fay = await world.newPerson('Fay');
    await fay.send('save_profile', {'default_currency': 'USD'});
    await ask(eve, fay.email);
    await ask(fay, eve.email);
    final fromEve = await world.requestFrom(eve, fay);
    final fromFay = await world.requestFrom(fay, eve);

    expect(await answer(fay, fromEve, accept: true), ok());
    expect(await answer(eve, fromFay, accept: true), gone());

    for (final person in [eve, fay]) {
      final overview = await person.api.overview();
      expect(overview.friends.single['id'], fromEve);
      expect(overview.incomingRequests, isEmpty);
    }
    // Her own request stays: without it, she would know that the address belongs to Eve.
    expect(await askedBy(eve), isEmpty);
    expect(await askedBy(fay), [eve.email]);
    expect(await remove(fay, fromFay), ok());
    expect(await askedBy(fay), isEmpty);
    expect(await friendsOf(fay), [eve.userId]);
    // Eve asked, but only Fay has a currency.
    expect(
      (await eve.read(hiddenGroupOf(eve, fay))).group,
      containsPair('default_currency', 'USD'),
    );
  });

  test('only the person who was asked can answer', () async {
    final eve = await world.newPerson('Eve');
    final fay = await world.newPerson('Fay');
    await ask(eve, fay.email);
    final id = await world.requestFrom(eve, fay);

    for (final accept in [true, false]) {
      expect(await answer(eve, id, accept: accept), gone());
      expect(await answer(world.cleo, id, accept: accept), gone());
      expect(await answer(fay, const Uuid().v4(), accept: accept), gone());
    }
    for (final wrong in <Json>[
      {'id': id},
      {'accept': true},
      {'id': id, 'accept': null},
      {'id': id, 'accept': 'yes'},
      {'id': 'eve', 'accept': true},
      {'id': id, 'accept': true, 'name': 'Eve'},
    ]) {
      await expectLater(
        fay.send('answer_friend_request', wrong),
        isRefused('invalid_payload'),
        reason: '$wrong',
      );
    }
    expect(await requestsTo(fay), [eve.userId]);
  });

  test('of "Withdraw" and "Accept" the first one counts', () async {
    final eve = await world.newPerson('Eve');
    final fay = await world.newPerson('Fay');
    await ask(eve, fay.email);
    final first = await world.requestFrom(eve, fay);
    expect(await remove(fay, first), gone(), reason: 'It is not her request');

    expect(await remove(eve, first), ok());
    expect(await requestsTo(fay), isEmpty);
    expect(await answer(fay, first, accept: true), gone());
    expect(await remove(eve, first), gone());

    await ask(eve, fay.email);
    final second = await world.requestFrom(eve, fay);
    expect(await answer(fay, second, accept: true), ok());
    expect(await remove(eve, second), ok());
    expect(await friendsOf(fay), isEmpty);
    expect(await fay.numberOf(hiddenGroupOf(eve, fay)), null);
  });

  test('friends with an open balance stay friends, and later the hidden group '
      'comes back with everything in it', () async {
    final eve = await world.newPerson('Eve');
    final fay = await world.newPerson('Fay');
    final friendship = await world.befriend(eve, fay);
    final trip = await world.newGroup(eve, friends: [fay]);
    final hidden = ContractGroup(hiddenGroupOf(eve, fay));
    final dinner = hidden.expense(
      paid: {hidden.of(eve): 900},
      owed: {hidden.of(fay): 900},
    );
    expect(await eve.send('save_expense', dinner), ok(2));

    for (final person in [eve, fay]) {
      await expectLater(
        remove(person, friendship),
        isRefused('member_has_balance'),
      );
    }
    await expectLater(
      eve.send('remove_friend', {'id': friendship, 'group_id': hidden.id}),
      isRefused('invalid_payload'),
    );
    expect(await remove(world.cleo, friendship), gone());

    await fay.send(
      'add_settlement',
      hidden.payment(from: hidden.of(fay), to: hidden.of(eve), amount: 900),
    );
    expect(await remove(fay, friendship), ok());

    expect(await friendsOf(eve), isEmpty);
    expect(await eve.numberOf(hidden.id), null);
    expect(await eve.numberOf(trip.id), 2, reason: 'Other groups stay');
    // An expense for two was still waiting on a phone.
    await expectLater(
      eve.send('save_expense', hidden.expense(paid: {hidden.of(eve): 1})),
      isRefused('not_a_member'),
    );
    await expectLater(
      eve.send('save_group_member', (await world.newGroup(eve)).add(fay)),
      isRefused('not_a_friend'),
    );

    await world.befriend(fay, eve);
    final page = await eve.read(hidden.id);
    expect(page.group['rev'], 5);
    expect(page.expenses.single['id'], dinner['id']);
    expect(page.settlements, hasLength(1));
    expect(await fay.numberOf(hidden.id), 5);
  });

  test('a hidden group has only a currency to change', () async {
    final hidden = ContractGroup(hiddenGroupOf(world.ana, world.ben));
    final rev = (await world.ana.numberOf(hidden.id))!;

    for (final (function, payload) in [
      ('save_group', {'id': hidden.id, 'name': 'Us'}),
      ('save_group', {'id': hidden.id, 'type': 'couple'}),
      ('save_group', {'id': hidden.id, 'simplify_debts': true}),
      ('save_group_member', hidden.add(world.dan)),
      ('save_group_member', hidden.add(world.ben)),
      (
        'save_group_member',
        {
          'group_id': hidden.id,
          'id': const Uuid().v4(),
          'placeholder_name': 'Tom',
        },
      ),
      ('remove_group_member', hidden.remove(world.ana)),
      ('delete_group', {'group_id': hidden.id}),
    ]) {
      await expectLater(
        world.ana.send(function, payload),
        isRefused('invalid_payload'),
        reason: '$function $payload',
      );
    }
    expect(
      await world.ben.send('save_group', {
        'id': hidden.id,
        'default_currency': 'JPY',
      }),
      ok(rev + 1),
    );
    expect(
      (await world.ana.read(hidden.id)).group,
      allOf(
        containsPair('default_currency', 'JPY'),
        containsPair('name', null),
        containsPair('type', 'direct'),
      ),
    );
  });

  test('a request to a friend stays open, and the friend does not see '
      'it', () async {
    final eve = await world.newPerson('Eve');
    final fay = await world.newPerson('Fay');
    await world.befriend(eve, fay);

    expect(await ask(eve, fay.email), ok());

    expect(await askedBy(eve), [fay.email]);
    expect(await requestsTo(fay), isEmpty);
    expect(
      await answer(
        fay,
        (await eve.api.overview()).outgoingRequests.single['id']! as String,
        accept: true,
      ),
      gone(),
    );
  });

  test('a request to an address without an account waits for it', () async {
    final eve = await world.newPerson('Eve');
    final email = 'gina-${const Uuid().v4()}@example.com';
    await ask(eve, email);

    final gina = await world.server.newPerson(email: email);

    expect(await requestsTo(gina), [eve.userId]);
  });

  test('requests of a disabled account are hidden until it is back', () async {
    final eve = await world.newPerson('Eve');
    final fay = await world.newPerson('Fay');
    await ask(eve, fay.email);
    final id = await world.requestFrom(eve, fay);

    await world.server.setStatus(eve.userId, 'disabled');
    expect(await requestsTo(fay), isEmpty);
    expect(await answer(fay, id, accept: true), gone());

    await world.server.setStatus(eve.userId, 'active');
    expect(await requestsTo(fay), [eve.userId]);
  });

  test('20 new requests a day are enough', () async {
    final eve = await world.newPerson('Eve');
    String email(int number) => 'friend-$number@example.com';
    for (var i = 1; i <= 20; i++) {
      expect(await ask(eve, email(i)), ok());
    }

    await expectLater(ask(eve, email(21)), hasReachedDailyLimit);
    expect(await ask(eve, email(20)), ok(), reason: 'It is no new one');
    expect(await askedBy(eve), hasLength(20));
  });

  test('somebody who deletes the account stays as a member without a '
      'name', () async {
    final eve = await world.newPerson('Eve');
    final fay = await world.newPerson('Fay');
    final gus = await world.newPerson('Gus');
    final friendship = await world.befriend(eve, fay);
    await world.befriend(eve, world.dan);
    await ask(eve, gus.email);
    await ask(gus, eve.email);
    final trip = await world.newGroup(
      eve,
      placeholders: ['Tom'],
      friends: [fay, world.dan],
    );
    final left = await world.newGroup(fay, friends: [eve]);
    await eve.send('remove_group_member', left.remove(eve));
    final hidden = ContractGroup(hiddenGroupOf(eve, fay));
    await eve.send(
      'save_expense',
      hidden.expense(paid: {hidden.of(eve): 900}, owed: {hidden.of(fay): 900}),
    );

    await world.server.deleteAccount(eve.userId);

    final overview = await fay.api.overview();
    expect(overview.friends, isEmpty);
    expect(overview.groups, {trip.id: 5, left.id: 4, hidden.id: 3});
    expect(await requestsTo(gus), isEmpty);
    expect(await askedBy(gus), [eve.email]);
    expect(await remove(fay, friendship), gone());

    final inTrip = await fay.read(trip.id);
    expect(inTrip.members.singleWhere((row) => row['id'] == trip.of(eve)), {
      'id': trip.of(eve),
      'user_id': eve.userId,
      'name': null,
      'avatar_path': null,
      'role': 'member',
      'rev': 5,
      'deleted_at': null,
    });
    expect(
      await fay.memberIn(trip.id, trip.of(fay)),
      allOf(containsPair('role', 'owner'), containsPair('rev', 5)),
      reason: 'She joined before Dan',
    );
    expect(
      await fay.memberIn(left.id, left.of(eve)),
      allOf(
        containsPair('name', null),
        containsPair('rev', 4),
        containsPair('deleted_at', isA<String>()),
      ),
    );

    // The debt with them can still be settled.
    expect(
      await fay.send(
        'add_settlement',
        hidden.payment(from: hidden.of(fay), to: hidden.of(eve), amount: 900),
      ),
      ok(4),
    );
    // They never become the owner, although they joined first. Whoever does can remove them, but nobody can
    // add them again.
    await fay.send('remove_group_member', trip.remove(fay));
    expect(
      await world.dan.send('remove_group_member', trip.remove(eve)),
      ok(7),
    );
    expect(
      await world.dan.memberIn(trip.id, trip.of(eve)),
      allOf(containsPair('name', null), containsPair('user_id', eve.userId)),
    );
    await expectLater(
      world.dan.send('save_group_member', trip.add(eve)),
      isRefused('not_a_friend'),
    );
  });
}
