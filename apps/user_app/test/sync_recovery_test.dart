import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/groups/domain/group.dart';

import 'support/console.dart';
import 'support/fake_sync_server.dart';
import 'support/sync_device.dart';
import 'support/sync_steps.dart';

/// What happens to the waiting changes when something comes in between: a lost answer, a limit, or a server
/// that changes in the middle of a run. The rules are in docs/decisions/0004-sync-and-write-path.md.
void main() {
  late FakeSyncServer server;
  late SyncDevice phone;
  late SyncDevice laptop;
  late SyncDevice bens;

  setUp(() async {
    server = serverWithFriends();
    phone = SyncDevice(server, ana);
    laptop = SyncDevice(server, ana);
    bens = SyncDevice(server, ben);
    for (final device in [phone, laptop, bens]) {
      await sync(device);
    }
    server.requests.clear();
  });

  /// The server saves the next change of [device], but the answer gets lost.
  Future<void> syncWithoutAnswer(SyncDevice device) async {
    device.api.onSave = (request, send) async {
      await send();
      throw offline;
    };
    expect(await device.engine.run(), SyncProblem.offline);
    goOnline(device);
  }

  Future<List<Object?>> changesOf(SyncDevice device) async => [
    for (final change in await device.changes())
      (change.kind, change.state, change.lastError),
  ];

  Future<Group> groupOn(SyncDevice device, String groupId) async =>
      (await device.group(groupId)).group;

  group('a second change after a lost answer', () {
    test('of a new group leaves alone what another device has changed '
        'since', () async {
      final trip = await newTrip(phone);
      await syncWithoutAnswer(phone);
      await sync(laptop);
      await laptop.call('save_group', {'id': trip, 'default_currency': 'USD'});
      await sync(laptop);
      final me = memberOf(trip, ana);
      await spend(laptop, trip, payer: me, among: {me}, currency: 'USD');
      await laptop.groups.edit(trip, simplifyDebts: true);
      await sync(laptop);

      await phone.groups.edit(trip, name: 'Porto');
      await expectEqual([phone, laptop]);

      final group = await groupOn(phone, trip);
      expect(
        (group.name, group.currency, group.simplifyDebts),
        ('Porto', 'USD', true),
      );
    });

    test('of a group leaves alone the name that a friend gave it '
        'since', () async {
      final trip = await newTrip(phone, friends: {ben});
      await expectEqual([phone, bens]);
      await phone.groups.edit(trip, name: 'Porto');
      await syncWithoutAnswer(phone);
      await sync(bens);
      await bens.groups.edit(trip, name: 'Faro');
      await sync(bens);

      await phone.groups.edit(trip, simplifyDebts: true);
      await expectEqual([phone, bens]);

      final group = await groupOn(bens, trip);
      expect((group.name, group.simplifyDebts), ('Faro', true));
    });

    test('of the profile leaves alone the newer name', () async {
      await phone.profiles.save(displayName: 'Anna');
      await syncWithoutAnswer(phone);
      await sync(laptop);
      await laptop.profiles.save(displayName: 'Ana Silva');
      await sync(laptop);

      await phone.profiles.saveLocale('de');
      await sync(phone);

      expect(await phone.profile(), ('Ana Silva', 'EUR', 'de'));
      expect(savedProfile(server, ana), ('Ana Silva', 'EUR', 'de'));
    });

    test('is not needed when it is the same again', () async {
      final trip = await newTrip(phone);
      await sync(phone);
      server.requests.clear();
      await phone.groups.edit(trip, name: 'Porto');
      await syncWithoutAnswer(phone);

      await phone.groups.edit(trip, name: 'Porto');
      await expectEqual([phone]);

      expect({
        for (final request in server.requests) request.opId,
      }, hasLength(1));
      expect((await groupOn(phone, trip)).name, 'Porto');
    });

    test('goes out together with the first one when the server never saved '
        'that', () async {
      final trip = await newTrip(phone, friends: {ben});
      await expectEqual([phone, bens]);
      await phone.groups.edit(trip, name: 'Porto');
      phone.api.onSave = (request, send) => throw offline;
      await phone.engine.run();
      await phone.groups.edit(trip, simplifyDebts: true);
      var count = 0;
      phone.api.onSave = (request, send) => ++count == 1
          ? throw SyncFailure.ofServer('PT409', 'currency_locked')
          : send();

      await consoleOf(() => sync(phone));
      goOnline(phone);
      await expectEqual([phone, bens]);

      final group = await groupOn(bens, trip);
      expect((group.name, group.simplifyDebts), ('Porto', true));
    });

    test('survives a new start of the app', () async {
      final trip = await newTrip(phone, friends: {ben});
      await expectEqual([phone, bens]);
      await phone.groups.edit(trip, name: 'Porto');
      await syncWithoutAnswer(phone);
      await sync(bens);
      await bens.groups.edit(trip, name: 'Faro');
      await sync(bens);
      await phone.groups.edit(trip, simplifyDebts: true);

      expect(await phone.newEngine().run(), isNull);

      await expectEqual([phone, bens]);
      expect((await groupOn(phone, trip)).name, 'Faro');
    });
  });

  group('after the limit of the day', () {
    test('for added friends, everything else still arrives', () async {
      final home = await newTrip(phone, friends: {ben});
      await expectEqual([phone, bens]);
      server.peopleAddedToday[ana] = 100;
      final other = await newTrip(phone);
      final cleoHere = await phone.groups.addFriend(other, cleo);
      final tom = await phone.groups.addPlaceholder(other, 'Tom');
      final me = memberOf(home, ana);
      final dinner = await spend(phone, home, payer: me, among: {me});

      expect(await phone.engine.run(), SyncProblem.later);

      await sync(bens);
      expect((await bens.expenses.watchGroup(home).first).single.id, dinner);
      final waiting = (await phone.changes()).single;
      expect((waiting.rowId, waiting.lastError), (cleoHere, 'daily_limit'));
      expect([
        for (final m in server.pageOf(ana, other)!['members']! as List) m,
      ], contains(containsPair('id', tom)));

      server.peopleAddedToday.clear();
      await expectEqual([phone, bens]);
    });

    test('a few changes that meet it do not hold up the rest for '
        'ever', () async {
      final trips = [for (var i = 0; i < 4; i++) await newTrip(phone)];
      await sync(phone);
      server.peopleAddedToday[ana] = 100;
      for (final trip in trips) {
        await phone.groups.addFriend(trip, ben);
      }
      final tom = await phone.groups.addPlaceholder(trips.first, 'Tom');
      Future<bool> hasTom() async =>
          !(await phone.changes()).any((change) => change.rowId == tom);

      expect(await phone.engine.run(), SyncProblem.later);
      expect(await hasTom(), isFalse);
      expect(await phone.engine.run(), SyncProblem.later);
      expect(await hasTom(), isTrue);
    });

    test('only a few more requests are sent in one run', () async {
      final trip = await newTrip(phone);
      await sync(phone);
      final me = memberOf(trip, ana);
      for (var i = 0; i < 10; i++) {
        await spend(phone, trip, payer: me, among: {me});
        await pay(
          phone,
          trip,
          from: me,
          to: await phone.groups.addPlaceholder(trip, 'Tom $i'),
        );
      }
      await phone.groups.edit(trip, name: 'Porto');
      server.requests.clear();
      server.writesToday[ana] = 2000;

      expect(await phone.engine.run(), SyncProblem.later);
      expect(server.requests, hasLength(1), reason: 'Not after a group');

      server.writesToday[ana] = 0;
      phone.api.onSave = (request, send) {
        if (request.function != 'save_group') server.writesToday[ana] = 2000;
        return send();
      };
      server.requests.clear();
      expect(await phone.engine.run(), SyncProblem.later);
      expect(
        [for (final request in server.requests) request.function],
        [
          'save_group',
          for (var i = 0; i < 3; i++) 'save_group_member',
          for (var i = 0; i < 3; i++) 'save_expense',
        ],
      );
    });
  });

  group('"not a member"', () {
    late String trip;
    late Map<String, Object?> bensMembership;

    setUp(() async {
      trip = await newTrip(phone, friends: {ben});
      await expectEqual([phone, bens]);
      bensMembership = {'group_id': trip, 'id': memberOf(trip, ben)};
    });

    test('is not the end of a change when the person is in the group '
        'again', () async {
      final benHere = memberOf(trip, ben);
      await spend(bens, trip, payer: benHere, among: {benHere});
      bens.api.onOverview = (send) async {
        bens.api.onOverview = null;
        final before = await send();
        await phone.call('remove_group_member', bensMembership);
        return before;
      };
      bens.api.onSave = (request, send) async {
        bens.api.onSave = null;
        try {
          return await send();
        } finally {
          await phone.call('save_group_member', {
            ...bensMembership,
            'user_id': ben,
          });
        }
      };

      await sync(bens);

      await expectEqual([bens, phone]);
      expect(await phone.expenses.watchGroup(trip).first, hasLength(1));
    });

    test('again and again ends the run, and the change waits', () async {
      await bens.groups.edit(trip, name: 'Porto');
      var count = 0;
      bens.api.onSave = (request, send) {
        count++;
        throw SyncFailure.ofServer('PT403', 'not_a_member');
      };

      expect(await bens.engine.run(), SyncProblem.later);

      expect(count, 2);
      expect(await changesOf(bens), [
        (OutboxKind.group, OutboxState.waiting, 'not_a_member'),
      ]);
      goOnline(bens);
      await expectEqual([bens, phone]);
    });
  });

  group('a backup is restored in the middle of a run', () {
    /// The server goes back to the backup before it gets the next change.
    void restoreBeforeNextChange(void Function() restore) =>
        phone.api.onSave = (request, send) {
          phone.api.onSave = null;
          restore();
          return send();
        };

    test('to before a group was made: the group comes back', () async {
      final restore = server.backup();
      final trip = await newTrip(phone, friends: {ben});
      await sync(phone);
      await phone.groups.edit(trip, name: 'Porto');
      await spend(
        phone,
        trip,
        payer: memberOf(trip, ana),
        among: {memberOf(trip, ben)},
      );
      restoreBeforeNextChange(restore);

      await consoleOf(phone.engine.run);

      await expectEqual([phone, bens]);
      expect((await groupOn(bens, trip)).name, 'Porto');
      expect((await bens.netsIn(trip))![memberOf(trip, ben)], -3000);
    });

    test('to before somebody was added: they and their expense come '
        'back', () async {
      final trip = await newTrip(phone, friends: {ben});
      await sync(phone);
      final restore = server.backup();
      final tom = await phone.groups.addPlaceholder(trip, 'Tom');
      await sync(phone);
      await spend(phone, trip, payer: memberOf(trip, ana), among: {tom});
      restoreBeforeNextChange(restore);

      await consoleOf(phone.engine.run);

      await expectEqual([phone, bens]);
      expect((await bens.netsIn(trip))![tom], -3000);
    });

    test(
      'after an answer got lost, to before the group was made: it is sent as '
      'a whole',
      () async {
        final restore = server.backup();
        final trip = await newTrip(phone);
        await sync(phone);
        await phone.groups.edit(trip, name: 'Porto');
        await syncWithoutAnswer(phone);
        restore();

        await expectEqual([phone, laptop]);

        expect((await groupOn(laptop, trip)).name, 'Porto');
      },
    );
  });
}
