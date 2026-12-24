import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:uuid/uuid.dart';

import 'contract_world.dart';

/// Groups and their members: `save_group`, `save_group_member`, `remove_group_member`, `delete_group`.
void groupRules(ContractWorld world) {
  String newId() => const Uuid().v4();

  Json tripWith(Json values) => {
    'id': newId(),
    'name': 'Lisbon Trip',
    'type': 'trip',
    'default_currency': 'EUR',
    ...values,
  };

  group('a new group', () {
    test('has its creator as the owner', () async {
      final trip = ContractGroup(newId());

      expect(
        await world.ana.send('save_group', {
          'id': trip.id,
          'name': '  Lisbon Trip ',
          'type': 'trip',
          'default_currency': 'EUR',
        }),
        ok(1),
      );

      final page = await world.ana.read(trip.id);
      expect(withoutTimes(page.group), {
        'id': trip.id,
        'name': 'Lisbon Trip',
        'type': 'trip',
        'default_currency': 'EUR',
        'simplify_debts': false,
        'created_by': world.ana.userId,
        'rev': 1,
      });
      expect(page.members, [
        {
          'id': trip.of(world.ana),
          'user_id': world.ana.userId,
          'name': 'Ana Silva',
          'avatar_path': null,
          'role': 'owner',
          'rev': 1,
          'deleted_at': null,
        },
      ]);
      expect(page.expenses, isEmpty);
      expect(page.settlements, isEmpty);
      expect((page.nextAfter, page.hasMore), (1, false));
      expect(await world.ana.numberOf(trip.id), 1);
    });

    test('that does not fit is refused, and its id stays free', () async {
      final id = newId();
      for (final wrong in <Json>[
        {'name': null},
        {'name': ' '},
        {'name': 'x' * 81},
        {'name': 'Lisbon\nTrip'},
        {'name': 'Trip\u202e'},
        {'type': 'direct'},
        {'type': 'party'},
        {'type': null},
        {'default_currency': 'eur'},
        {'default_currency': 'XTS'},
        {'default_currency': null},
        {'simplify_debts': 'true'},
        {'simplify_debts': null},
        {'rev': 7},
        {'created_by': world.ben.userId},
      ]) {
        await expectLater(
          world.ana.send('save_group', tripWith({'id': id, ...wrong})),
          isRefused('invalid_payload'),
          reason: '$wrong',
        );
      }
      for (final missing in ['name', 'type', 'default_currency']) {
        await expectLater(
          world.ana.send('save_group', tripWith({'id': id})..remove(missing)),
          isRefused('invalid_payload'),
          reason: 'without $missing',
        );
      }
      expect(await world.ana.numberOf(id), null);

      final longest = tripWith({'id': id, 'name': '😀' * 80});
      expect(await world.ana.send('save_group', longest), ok(1));
    });

    test('needs a random id', () async {
      for (final id in [null, 7, 'trip', newId().toUpperCase()]) {
        await expectLater(
          world.ana.send('save_group', tripWith({'id': id})),
          isRefused('invalid_payload'),
          reason: '$id',
        );
      }
      // Whoever tries the id of a hidden group learns nothing from the answer.
      for (final (one, other) in [
        (world.ana.userId, world.ben.userId),
        (world.cleo.userId, world.ben.userId),
      ]) {
        final [first, second] = [one, other]..sort();
        await expectLater(
          world.cleo.send(
            'save_group',
            tripWith({'id': const Uuid().v5(first, second)}),
          ),
          isRefused('not_a_member'),
        );
      }
    });
  });

  group('an edit of a group', () {
    test('changes what it names, for everybody', () async {
      final trip = await world.newGroup(world.ana, friends: [world.ben]);
      final before = (await world.ana.read(trip.id)).group;
      expect(before['updated_at'], before['created_at'], reason: 'Ben is new');

      expect(
        await world.ben.send('save_group', {
          'id': trip.id,
          'name': 'Porto',
          'simplify_debts': true,
        }),
        ok(3),
      );
      expect(
        await world.ana.send('save_group', {'id': trip.id, 'type': 'home'}),
        ok(4),
      );

      final page = await world.ana.read(trip.id);
      expect(withoutTimes(page.group), {
        'id': trip.id,
        'name': 'Porto',
        'type': 'home',
        'default_currency': 'EUR',
        'simplify_debts': true,
        'created_by': world.ana.userId,
        'rev': 4,
      });
      expect(page.group['created_at'], before['created_at']);
      expect(page.group['updated_at'], isNot(before['updated_at']));
      expect([for (final member in page.members) member['rev']]..sort(), [
        1,
        2,
      ]);
    });

    test('that does not fit is refused', () async {
      final trip = await world.newGroup(world.ana);
      for (final wrong in <Json>[
        {'name': null},
        {'type': 'direct'},
        {'default_currency': 'XTS'},
        {'simplify_debts': 1},
        {'deleted_at': null},
      ]) {
        await expectLater(
          world.ana.send('save_group', {'id': trip.id, ...wrong}),
          isRefused('invalid_payload'),
          reason: '$wrong',
        );
      }
      expect(await world.ana.numberOf(trip.id), 1);
    });

    test('is also a new group that is sent again, because the answer was '
        'lost', () async {
      final trip = tripWith({});
      expect(await world.ana.send('save_group', trip), ok(1));

      expect(
        await world.ana.send('save_group', {
          ...trip,
          'default_currency': 'INR',
        }),
        ok(2),
      );

      expect(
        (await world.ana.read(trip['id']! as String)).group,
        containsPair('default_currency', 'INR'),
      );
    });

    test('changes the currency only while no amount is there', () async {
      final trip = await world.newGroup(world.ana, friends: [world.ben]);
      final ana = trip.of(world.ana);
      final ben = trip.of(world.ben);
      Future<Answer> change(String currency) => world.ana.send('save_group', {
        'id': trip.id,
        'default_currency': currency,
      });
      expect(await change('INR'), ok(3));

      final dinner = trip.expense(paid: {ana: 900}, currency: 'INR');
      await world.ana.send('save_expense', dinner);
      await expectLater(change('EUR'), isRefused('currency_locked'));
      expect(await change('INR'), ok(5), reason: 'It is no change');

      await world.ana.send('save_expense', {...dinner, 'deleted': true});
      expect(await change('EUR'), ok(7));

      final payment = trip.payment(from: ben, to: ana);
      await world.ana.send('add_settlement', payment);
      await world.ana.send(
        'add_settlement',
        trip.undo(payment['id']! as String),
      );
      await expectLater(change('INR'), isRefused('currency_locked'));
    });
  });

  test('only active members reach a group, and nobody else learns that it '
      'exists', () async {
    final trip = await world.newGroup(
      world.ana,
      friends: [world.ben, world.dan],
      placeholders: ['Tom'],
    );
    final deleted = await world.newGroup(world.ana, friends: [world.ben]);
    await world.ana.send('delete_group', {'group_id': deleted.id});
    expect(
      await world.ben.send('remove_group_member', trip.remove(world.ben)),
      ok(5),
    );

    for (final (person, group) in [
      (world.cleo, trip),
      (world.ben, trip),
      (world.ben, deleted),
      (world.ana, deleted),
      (world.ana, ContractGroup(newId())),
    ]) {
      final member = group.of(person);
      final payment = group.payment(from: member, to: newId());
      for (final (function, payload) in [
        if (group == trip || group == deleted) ...[
          ('save_group', {'id': group.id, 'name': 'Mine'}),
          // Nobody can take the id over.
          ('save_group', tripWith({'id': group.id})),
        ],
        ('save_group_member', group.add(person)),
        (
          'save_group_member',
          {'group_id': group.id, 'id': newId(), 'placeholder_name': 'Eve'},
        ),
        ('save_expense', group.expense(paid: {member: 100})),
        ('add_settlement', payment),
        ('add_settlement', group.undo(newId())),
        ('remove_group_member', group.remove(person)),
        ('delete_group', {'group_id': group.id}),
        // The membership comes before the content.
        ('save_expense', {'id': newId(), 'group_id': group.id, 'eve': 1}),
      ]) {
        await expectLater(
          person.send(function, payload),
          isRefused('not_a_member'),
          reason: '$function $payload',
        );
      }
      expect(await person.api.group(group.id, after: 0), null);
      expect(await person.numberOf(group.id), null);
    }
    expect(await world.ana.numberOf(trip.id), 5);
  });

  test('a request without a real id is wrong, whoever sends it', () async {
    final trip = await world.newGroup(world.ana);
    final member = trip.of(world.cleo);
    for (final (function, payload) in [
      ('save_group_member', trip.add(world.cleo)),
      ('remove_group_member', trip.remove(world.cleo)),
      ('save_expense', trip.expense(paid: {member: 100})),
      ('add_settlement', trip.payment(from: member, to: newId())),
      ('add_settlement', trip.undo(newId())),
    ]) {
      for (final wrong in <Json>[
        {...payload}..remove('id'),
        {...payload, 'id': 'mine'},
        {...payload}..remove('group_id'),
      ]) {
        await expectLater(
          world.cleo.send(function, wrong),
          isRefused('invalid_payload'),
          reason: '$function $wrong',
        );
      }
    }
  });

  group('a member', () {
    test('who is a friend is added once, also from two phones', () async {
      final trip = await world.newGroup(world.ana, friends: [world.ben]);

      expect(
        await world.ana.send('save_group_member', trip.add(world.dan)),
        ok(3),
      );
      await world.ana.send('save_group', {'id': trip.id, 'name': 'Porto'});
      // Dan is no friend of Ben. He is in the group already, so that does not matter.
      expect(
        await world.ben.send('save_group_member', trip.add(world.dan)),
        ok(3),
      );

      expect(await world.dan.numberOf(trip.id), 4);
      expect(await world.dan.memberIn(trip.id, trip.of(world.dan)), {
        'id': trip.of(world.dan),
        'user_id': world.dan.userId,
        'name': 'Dan Okoye',
        'avatar_path': null,
        'role': 'member',
        'rev': 3,
        'deleted_at': null,
      });
    });

    test('has to be a friend of the one who adds them', () async {
      final trip = await world.newGroup(world.ana, friends: [world.ben]);
      final nobody = newId();

      for (final (person, payload) in [
        (world.ana, trip.add(world.cleo)),
        (world.ben, trip.add(world.dan)),
        // Nobody finds out which ids exist.
        (
          world.ana,
          {
            'group_id': trip.id,
            'id': const Uuid().v5(trip.id, nobody),
            'user_id': nobody,
          },
        ),
      ]) {
        await expectLater(
          person.send('save_group_member', payload),
          isRefused('not_a_friend'),
        );
      }
    });

    test('that does not fit is refused', () async {
      final trip = await world.newGroup(world.ana, placeholders: ['Tom']);
      final other = await world.newGroup(world.ana, placeholders: ['Uma']);
      final tom = trip.placeholders.single;
      for (final wrong in <Json>[
        {...trip.add(world.ben), 'id': newId()},
        {...trip.add(world.ben), 'id': other.of(world.ben)},
        {...trip.add(world.ben), 'id': tom},
        {...trip.add(world.ben), 'placeholder_name': 'Ben'},
        {...trip.add(world.ben), 'user_id': null},
        {...trip.add(world.ben), 'role': 'owner'},
        {'group_id': trip.id, 'id': newId()},
        {'id': trip.of(world.ana), 'placeholder_name': 'Ana'},
        {'id': trip.of(world.ben), 'placeholder_name': 'Ben'},
        {'id': other.placeholders.single, 'placeholder_name': 'Uma'},
        {'id': newId(), 'placeholder_name': null},
        {'id': newId(), 'placeholder_name': ''},
        {'id': newId(), 'placeholder_name': 'x' * 51},
        {'id': 'tom', 'placeholder_name': 'Tom'},
        {'id': null, 'placeholder_name': 'Tom'},
        {'group_id': null, 'id': newId(), 'placeholder_name': 'Tom'},
        {'group_id': 'trip', 'id': newId(), 'placeholder_name': 'Tom'},
      ]) {
        await expectLater(
          world.ana.send('save_group_member', {'group_id': trip.id, ...wrong}),
          isRefused('invalid_payload'),
          reason: '$wrong',
        );
      }
      expect(await world.ana.numberOf(trip.id), 2);
    });

    test('is active again when the request that added them is repeated after '
        '90 days', () async {
      final trip = await world.newGroup(world.ana);
      final adding = world.ana.request(
        'save_group_member',
        trip.add(world.ben),
      );
      expect(await world.ana.resend(adding), ok(2));
      await world.server.forgetRequestsOf(world.ana.userId);

      expect(await world.ana.resend(adding), ok(2));

      await world.ben.send('remove_group_member', trip.remove(world.ben));
      await world.server.forgetRequestsOf(world.ana.userId);
      expect(await world.ana.resend(adding), ok(4));
      expect(await world.ben.numberOf(trip.id), 4);
    });

    test('without an account has a name that everybody can change', () async {
      final trip = await world.newGroup(
        world.ana,
        friends: [world.ben],
        placeholders: ['Tom', 'Tom'],
      );
      final tom = trip.placeholders.first;

      expect(
        await world.ben.send('save_group_member', {
          'group_id': trip.id,
          'id': tom,
          'placeholder_name': ' Tom Berg ',
        }),
        ok(5),
      );

      expect(await world.ana.memberIn(trip.id, tom), {
        'id': tom,
        'user_id': null,
        'name': 'Tom Berg',
        'avatar_path': null,
        'role': 'member',
        'rev': 5,
        'deleted_at': null,
      });
      // Two phones that add a "Tom" make two of them.
      expect(
        await world.ana.memberIn(trip.id, trip.placeholders.last),
        containsPair('name', 'Tom'),
      );
    });

    test('is one of at most 100 active people', () async {
      final trip = await world.newGroup(
        world.ana,
        placeholders: [for (var i = 2; i <= 100; i++) 'Person $i'],
      );
      Json placeholder(String id, String name) => {
        'group_id': trip.id,
        'id': id,
        'placeholder_name': name,
      };
      final last = trip.placeholders.last;
      final removeLast = {'group_id': trip.id, 'id': last};
      Future<void> expectFull(Json member) => expectLater(
        world.ana.send('save_group_member', member),
        isRefused('group_full'),
      );

      await expectFull(trip.add(world.ben));
      await expectFull(placeholder(newId(), 'Person 101'));
      await expectLater(
        world.ana.send('save_group_member', trip.add(world.cleo)),
        isRefused('not_a_friend'),
      );
      // Who is in the group already needs no room.
      expect(
        await world.ana.send('save_group_member', placeholder(last, 'Tom')),
        ok(101),
      );
      expect(
        await world.ana.send('save_group_member', trip.add(world.ana)),
        ok(1),
      );

      // Somebody who left makes room, and needs it to come back.
      await world.ana.send('remove_group_member', removeLast);
      expect(
        await world.ana.send('save_group_member', trip.add(world.ben)),
        ok(103),
      );
      await expectFull(placeholder(last, 'Tom'));
      await world.ana.send('remove_group_member', trip.remove(world.ben));
      expect(
        await world.ana.send('save_group_member', placeholder(last, 'Tom')),
        ok(105),
      );
      await expectFull(trip.add(world.ben));
      expect((await world.ana.read(trip.id)).members, hasLength(101));
    });

    test('has a new name in every group where they are active', () async {
      final eve = await world.newPerson('Eve');
      await world.befriend(world.ana, eve);
      final trip = await world.newGroup(world.ana, friends: [eve]);
      final home = await world.newGroup(eve);
      final left = await world.newGroup(world.ana, friends: [eve]);
      await eve.send('remove_group_member', left.remove(eve));

      expect(await eve.send('save_profile', {'display_name': 'Eva'}), ok());

      expect(
        await world.ana.memberIn(trip.id, trip.of(eve)),
        allOf(containsPair('name', 'Eva'), containsPair('rev', 3)),
      );
      expect(await world.ana.numberOf(trip.id), 3);
      expect(await eve.numberOf(home.id), 2);
      expect(
        await world.ana.memberIn(left.id, left.of(eve)),
        allOf(containsPair('name', 'Eve'), containsPair('rev', 3)),
      );

      // Only a real change of the name counts.
      await eve.send('save_profile', {'display_name': 'Eva', 'locale': 'de'});
      expect(await eve.numberOf(home.id), 2);
    });
  });

  test(
    'others see the picture of a friend, of an active member and of somebody '
    'who asks them',
    () async {
      final eve = await world.newPerson('Eve');
      final fay = await world.newPerson('Fay');
      await world.befriend(eve, fay);
      final trip = await world.newGroup(eve, friends: [fay]);
      Future<String> newPicture(ContractPerson person) async {
        final path = '${person.userId}/${const Uuid().v4()}.jpg';
        expect(await person.send('save_profile', {'avatar_path': path}), ok());
        return path;
      }

      final fays = await newPicture(fay);
      final cleos = await newPicture(world.cleo);
      await world.cleo.send('request_friend', {'email': fay.email});

      expect((await fay.api.overview()).me, containsPair('avatar_path', fays));
      expect(
        (await eve.api.overview()).friends.single,
        containsPair('avatar_path', fays),
      );
      expect(
        (await fay.api.overview()).incomingRequests.single,
        containsPair('avatar_path', cleos),
      );
      expect(
        await eve.memberIn(trip.id, trip.of(fay)),
        allOf(containsPair('avatar_path', fays), containsPair('rev', 3)),
      );

      await fay.send('remove_group_member', trip.remove(fay));
      expect(
        await eve.memberIn(trip.id, trip.of(fay)),
        containsPair('avatar_path', null),
      );
      expect(await fay.send('save_profile', {'avatar_path': null}), ok());
      expect(
        (await eve.api.overview()).friends.single,
        containsPair('avatar_path', null),
      );
    },
  );

  test('a new name counts as one more write for each group, but never for more '
      'than 200', () async {
    final eve = await world.newPerson('Eve');
    Future<Answer> rename(String name) =>
        eve.send('save_profile', {'display_name': name});
    final trip = await world.newGroup(eve);
    for (var i = 2; i <= 3; i++) {
      await world.newGroup(eve);
    }

    await world.server.setWritesToday(eve.userId, 1997);
    await expectLater(rename('Eva'), hasReachedDailyLimit);
    expect((await eve.api.overview()).me, containsPair('display_name', 'Eve'));
    expect(await eve.numberOf(trip.id), 1);
    await world.server.setWritesToday(eve.userId, 1996);
    expect(await rename('Eva'), ok());
    await expectLater(rename('Eva'), hasReachedDailyLimit);

    // Without a new name it is one write.
    await world.server.setWritesToday(eve.userId, 1999);
    expect(
      await eve.send('save_profile', {'display_name': 'Eva', 'locale': 'de'}),
      ok(),
    );

    await world.server.setWritesToday(eve.userId, 0);
    for (var i = 4; i <= 201; i++) {
      await world.newGroup(eve);
    }
    await world.server.setWritesToday(eve.userId, 1800);
    await expectLater(rename('Eve'), hasReachedDailyLimit);
    await world.server.setWritesToday(eve.userId, 1799);
    expect(await rename('Eve'), ok());
    expect(await eve.numberOf(trip.id), 3);
  });

  group('leaving', () {
    test('is for oneself, removing for the owner', () async {
      final trip = await world.newGroup(
        world.ana,
        friends: [world.ben, world.dan],
        placeholders: ['Tom'],
      );
      final tom = {'group_id': trip.id, 'id': trip.placeholders.single};

      for (final payload in [trip.remove(world.dan), tom]) {
        await expectLater(
          world.ben.send('remove_group_member', payload),
          isRefused('not_owner'),
        );
      }
      await expectLater(
        world.ana.send('remove_group_member', {
          'group_id': trip.id,
          'id': newId(),
        }),
        isRefused('member_not_found'),
      );
      for (final wrong in <Json>[
        {'group_id': trip.id},
        {'id': trip.of(world.ben)},
        {...trip.remove(world.ben), 'reason': 'none'},
      ]) {
        await expectLater(
          world.ana.send('remove_group_member', wrong),
          isRefused('invalid_payload'),
          reason: '$wrong',
        );
      }

      final leaving = world.ben.request(
        'remove_group_member',
        trip.remove(world.ben),
      );
      expect(await world.ben.resend(leaving), ok(5));
      expect(await world.ben.resend(leaving), ok(5), reason: 'The same answer');
      expect(await world.ana.send('remove_group_member', tom), ok(6));
      expect(await world.ana.send('remove_group_member', tom), gone(6));

      expect(
        await world.ana.memberIn(trip.id, trip.of(world.ben)),
        allOf(
          containsPair('name', 'Ben Roth'),
          containsPair('role', 'member'),
          containsPair('rev', 5),
          containsPair('deleted_at', isA<String>()),
        ),
      );
      expect(
        await world.ana.memberIn(trip.id, trip.placeholders.single),
        allOf(
          containsPair('name', 'Tom'),
          containsPair('deleted_at', isA<String>()),
        ),
      );
    });

    test('needs a balance of 0', () async {
      final trip = await world.newGroup(world.ana, friends: [world.ben]);
      final ana = trip.of(world.ana);
      final ben = trip.of(world.ben);
      await world.ana.send(
        'save_expense',
        trip.expense(paid: {ana: 3000}, owed: {ana: 1500, ben: 1500}),
      );

      for (final (person, payload) in [
        (world.ben, trip.remove(world.ben)),
        (world.ana, trip.remove(world.ben)),
        (world.ana, trip.remove(world.ana)),
      ]) {
        await expectLater(
          person.send('remove_group_member', payload),
          isRefused('member_has_balance'),
        );
      }

      await world.ben.send('add_settlement', trip.payment(from: ben, to: ana));
      expect(
        await world.ben.send('remove_group_member', trip.remove(world.ben)),
        ok(5),
      );
    });

    test('of the owner makes the one who joined first the owner', () async {
      final trip = await world.newGroup(
        world.ana,
        friends: [world.ben, world.dan],
        placeholders: ['Tom'],
      );
      // Ben has joined again, so Dan is there for longer now.
      await world.ben.send('remove_group_member', trip.remove(world.ben));
      await world.ana.send('save_group_member', trip.add(world.ben));

      expect(
        await world.ana.send('remove_group_member', trip.remove(world.ana)),
        ok(7),
      );

      final page = await world.dan.read(trip.id);
      expect(
        {
          for (final member in page.members)
            member['id']: (member['role'], member['rev']),
        },
        {
          trip.of(world.ana): ('member', 7),
          trip.of(world.ben): ('member', 6),
          trip.of(world.dan): ('owner', 7),
          trip.placeholders.single: ('member', 4),
        },
      );
      expect(
        await world.dan.send('remove_group_member', trip.remove(world.ben)),
        ok(8),
      );
    });

    test('of the last person with an account deletes the group, whatever '
        'the others owe each other', () async {
      final trip = await world.newGroup(
        world.ana,
        placeholders: ['Tom', 'Uma'],
      );
      final [tom, uma] = trip.placeholders;
      await world.ana.send(
        'save_expense',
        trip.expense(paid: {tom: 900}, owed: {uma: 900}),
      );

      expect(
        await world.ana.send('remove_group_member', trip.remove(world.ana)),
        ok(5),
      );

      expect(await world.ana.numberOf(trip.id), null);
      // The app was closed before the answer came, and the person tries again.
      await expectLater(
        world.ana.send('remove_group_member', trip.remove(world.ana)),
        isRefused('not_a_member'),
      );
    });

    test('of the last two at the same moment deletes the group', () async {
      final trip = await world.newGroup(world.ana, friends: [world.ben]);

      final answers = await Future.wait([
        world.ana.send('remove_group_member', trip.remove(world.ana)),
        world.ben.send('remove_group_member', trip.remove(world.ben)),
      ]);

      expect(answers, unorderedEquals([ok(3), ok(4)]));
      expect(await world.ana.numberOf(trip.id), null);
      expect(await world.ben.numberOf(trip.id), null);
    });

    test('and an expense at the same moment: the first one counts', () async {
      final trip = await world.newGroup(world.ana, friends: [world.ben]);
      final ana = trip.of(world.ana);
      final ben = trip.of(world.ben);
      Future<Object> resultOf(Future<Answer> request) async {
        try {
          return await request;
        } on SyncFailure catch (failure) {
          return failure.code;
        }
      }

      final [expense, leave] = await Future.wait([
        resultOf(
          world.ana.send(
            'save_expense',
            trip.expense(paid: {ana: 100}, owed: {ben: 100}),
          ),
        ),
        resultOf(world.ben.send('remove_group_member', trip.remove(world.ben))),
      ]);

      expect((
        expense,
        leave,
      ), isIn([(ok(3), 'member_has_balance'), ('member_left', ok(3))]));
    });

    test('is not for ever', () async {
      final trip = await world.newGroup(
        world.ana,
        friends: [world.ben, world.dan],
        placeholders: ['Tom'],
      );
      final tom = {'group_id': trip.id, 'id': trip.placeholders.single};
      await world.ana.send('remove_group_member', trip.remove(world.dan));
      await world.ana.send('remove_group_member', tom);

      await expectLater(
        world.ben.send('save_group_member', trip.add(world.dan)),
        isRefused('not_a_friend'),
      );
      expect(
        await world.ana.send('save_group_member', trip.add(world.dan)),
        ok(7),
      );
      // An offline rename arrives for a placeholder who was removed.
      expect(
        await world.ben.send('save_group_member', {
          ...tom,
          'placeholder_name': 'Thomas',
        }),
        ok(8),
      );

      expect(
        await world.dan.memberIn(trip.id, trip.of(world.dan)),
        allOf(containsPair('rev', 7), containsPair('deleted_at', null)),
      );
      expect(
        await world.dan.memberIn(trip.id, trip.placeholders.single),
        allOf(
          containsPair('name', 'Thomas'),
          containsPair('rev', 8),
          containsPair('deleted_at', null),
        ),
      );
    });
  });

  test('only the owner deletes a group, also one with open balances', () async {
    final trip = await world.newGroup(world.ana, friends: [world.ben]);
    final ana = trip.of(world.ana);
    final ben = trip.of(world.ben);
    await world.ana.send(
      'save_expense',
      trip.expense(paid: {ana: 900}, owed: {ben: 900}),
    );
    await expectLater(
      world.ben.send('delete_group', {'group_id': trip.id}),
      isRefused('not_owner'),
    );
    for (final wrong in <Json>[
      {},
      {'group_id': 'trip'},
      {'group_id': trip.id, 'id': trip.id},
    ]) {
      await expectLater(
        world.ana.send('delete_group', wrong),
        isRefused('invalid_payload'),
        reason: '$wrong',
      );
    }

    final deletion = world.ana.request('delete_group', {'group_id': trip.id});
    expect(await world.ana.resend(deletion), ok(4));
    expect(await world.ana.resend(deletion), ok(4), reason: 'The same answer');

    expect(await world.ana.numberOf(trip.id), null);
    expect(await world.ben.numberOf(trip.id), null);
    await expectLater(
      world.ana.send('delete_group', {'group_id': trip.id}),
      isRefused('not_a_member'),
    );
  });
}
