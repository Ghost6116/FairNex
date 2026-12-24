import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/ids.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/groups/domain/group.dart';
import 'package:user_app/features/groups/domain/group_type.dart';
import 'package:uuid/uuid.dart';

import 'support/console.dart';
import 'support/fake_sync_server.dart';
import 'support/sync_device.dart';
import 'support/sync_steps.dart';

/// Groups and members between devices. Many names here are rows of the table "What happens when" in
/// docs/SYNC_CONTRACT.md.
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
      expect(await device.engine.run(), isNull);
    }
    server.requests.clear();
  });

  /// A trip of Ana and Ben that all three devices have.
  Future<String> sharedTrip() async {
    final trip = await newTrip(phone, friends: {ben});
    await expectEqual([phone, laptop, bens]);
    server.requests.clear();
    return trip;
  }

  Future<GroupRow?> rowOf(SyncDevice device, String groupId) =>
      (device.database.select(
        device.database.groups,
      )..where((row) => row.id.equals(groupId))).getSingleOrNull();

  Future<GroupMemberRow> memberRow(SyncDevice device, String id) =>
      (device.database.select(
        device.database.groupMembers,
      )..where((row) => row.id.equals(id))).getSingle();

  /// Somebody spends money in a group. The amounts do not matter here, only the numbers of the rows.
  Future<String> spend(SyncDevice device, String groupId) async {
    final member = memberIdOf(groupId: groupId, userId: device.userId);
    final id = const Uuid().v4();
    final answer = await device.call('save_expense', {
      'id': id,
      'group_id': groupId,
      'description': 'Dinner',
      'total_minor': 100,
      'currency': 'EUR',
      'split_method': 'equal',
      'expense_date': '2026-12-23',
      'payers': [
        {'member_id': member, 'paid_minor': 100},
      ],
      'splits': [
        {'member_id': member, 'owed_minor': 100, 'weight': null},
      ],
      'items': <Json>[],
    });
    expect(answer.result, SyncResult.ok);
    return id;
  }

  group('sending', () {
    test('a group is created offline with members: sent in the order of the '
        'contract', () async {
      goOffline(phone);
      final trip = await phone.groups.create(
        name: 'Lisbon',
        type: GroupType.trip,
        currency: 'EUR',
        simplifyDebts: true,
        friendIds: {ben},
        placeholders: ['Tom'],
      );
      expect(await phone.engine.run(), SyncProblem.offline);
      // It works at once, with an amount of zero for everybody.
      final before = await phone.group(trip);
      expect((before.group.isNew, before.group.isComplete), (true, true));
      expect(before.group.waiting, 3);
      goOnline(phone);

      await expectEqual([phone, laptop, bens]);

      expect(
        [for (final request in server.requests) request.function],
        ['save_group', 'save_group_member', 'save_group_member'],
      );
      expect(server.requests.first.payload, {
        'id': trip,
        'name': 'Lisbon',
        'type': 'trip',
        'default_currency': 'EUR',
        'simplify_debts': true,
      });
      expect(await bens.namesIn(trip), ['Ben', 'Ana', 'Tom']);
      final after = await phone.group(trip);
      expect((after.group.isNew, after.group.waiting), (false, 0));
      expect(after.members.first.isOwner, isTrue);
    });

    test('if the group is rejected, nothing else of it is sent', () async {
      final trip = await newTrip(phone, friends: {ben});
      final other = await newTrip(phone, friends: {cleo});
      phone.api.onSave = (request, send) => request.payload['id'] == trip
          ? throw SyncFailure.ofServer('PT409', 'too_many_groups')
          : send();

      await consoleOf(() => sync(phone));
      await consoleOf(() => sync(phone));

      expect(
        [for (final request in server.requests) request.payload['id']],
        [other, memberIdOf(groupId: other, userId: cleo)],
      );
      final group = (await phone.group(trip)).group;
      expect(group.isNew, isTrue);
      expect(group.waiting, 1);
      expect(group.rejected.single.error, 'too_many_groups');
    });

    test('"Try again" for the group also sends what waited for it', () async {
      final trip = await newTrip(phone, friends: {ben});
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT409', 'too_many_groups');
      await consoleOf(() => sync(phone));
      phone.api.onSave = null;

      await phone.engine.retry(OutboxKind.group, trip);

      await expectEqual([phone, bens]);
      expect(await bens.namesIn(trip), ['Ben', 'Ana']);
    });

    test('of a known group, only the changed fields go out', () async {
      final trip = await sharedTrip();
      await phone.groups.edit(trip, name: 'Porto');
      await bens.groups.edit(trip, simplifyDebts: true);

      await sync(phone);
      expect(server.requests.single.payload, {'id': trip, 'name': 'Porto'});

      await expectEqual([bens, phone, laptop]);
      final group = (await laptop.group(trip)).group;
      expect((group.name, group.simplifyDebts), ('Porto', true));
    });

    test('somebody else changes the group between two requests', () async {
      final trip = await sharedTrip();
      await phone.groups.edit(trip, name: 'Porto');
      await phone.groups.addPlaceholder(trip, 'Tom');
      var isFirst = true;
      phone.api.onSave = (request, send) async {
        final answer = await send();
        if (isFirst) {
          isFirst = false;
          await bens.groups.addPlaceholder(trip, 'Mia');
          await sync(bens);
        }
        return answer;
      };

      await expectEqual([phone, bens]);

      expect(await phone.namesIn(trip), ['Ana', 'Ben', 'Mia', 'Tom']);
    });

    test('the app missed the answer to a new group and sends it again with '
        'another currency', () async {
      final trip = await newTrip(phone);
      phone.api.onSave = (request, send) async {
        await send();
        throw offline;
      };
      expect(await phone.engine.run(), SyncProblem.offline);
      phone.api.onSave = null;

      expect(await phone.groups.changeCurrencyOfNew(trip, 'INR'), isTrue);

      await expectEqual([phone, laptop]);
      expect((await laptop.group(trip)).group.currency, 'INR');
    });

    test('the currency of a new group is changed while its first request is on '
        'the way', () async {
      final trip = await newTrip(phone);
      phone.api.onSave = (request, send) async {
        phone.api.onSave = null;
        final answer = await send();
        expect(await phone.groups.changeCurrencyOfNew(trip, 'INR'), isTrue);
        return answer;
      };

      await expectEqual([phone, laptop]);

      expect((await laptop.group(trip)).group.currency, 'INR');
      expect(await phone.groups.changeCurrencyOfNew(trip, 'USD'), isFalse);
      expect((await phone.group(trip)).group.currency, 'INR');
      expect(await phone.changes(), isEmpty);
    });

    test('the own member of a new group counts as sent with the '
        'group', () async {
      final trip = await newTrip(phone);
      phone.api.onGroup = (groupId, after, send) => throw offline;

      expect(await phone.engine.run(), SyncProblem.offline);

      // Otherwise an expense that names this person would have to wait.
      final own = memberIdOf(groupId: trip, userId: ana);
      expect((await memberRow(phone, own)).rev, 1);
    });

    test('after an answer with the number R, the cursor is at most '
        'R - 1', () async {
      final trip = await sharedTrip();
      await phone.groups.addFriend(trip, cleo);
      await bens.groups.addFriend(trip, cleo);
      await sync(bens);
      // The limit of the day: the row of Ben comes with a page, but it is kept out.
      server.writesToday[ana] = 2000;
      expect(await phone.engine.run(), SyncProblem.later);
      expect((await rowOf(phone, trip))!.cursor, 3);

      server.writesToday[ana] = 0;
      phone.api.onGroup = (groupId, after, send) => throw offline;
      expect(await phone.engine.run(), SyncProblem.offline);

      expect(await phone.changes(), isEmpty);
      expect((await rowOf(phone, trip))!.cursor, 2);
      goOnline(phone);
      await expectEqual([phone, bens]);
    });

    test('an answer without a number does not count', () async {
      await newTrip(phone);
      phone.api.onSave = (request, send) async =>
          const SyncAnswer(SyncResult.ok);

      await consoleOf(
        () async => expect(await phone.engine.run(), SyncProblem.later),
      );

      expect((await phone.changes()).single.tries, 1);
      phone.api.onSave = null;
      await expectEqual([phone, laptop]);
    });
  });

  group('members', () {
    test('two phones add the same friend offline', () async {
      final trip = await sharedTrip();
      final id = await phone.groups.addFriend(trip, cleo);
      expect(await bens.groups.addFriend(trip, cleo), id);
      await sync(phone);
      // Cleo is no friend of Ben any more when his request arrives.
      final bensFriends = await bens.database.friends.all().get();
      await bens.call('remove_friend', {
        'id': bensFriends.singleWhere((friend) => friend.userId == cleo).id,
      });

      await expectEqual([bens, phone, laptop]);

      expect(await phone.namesIn(trip), ['Ana', 'Ben', 'Cleo']);
      // Everything after the number of that row is loaded again.
      expect((await rowOf(bens, trip))!.cursor, numberOf(server, trip));
    });

    test('two phones add a placeholder "Tom" offline', () async {
      final trip = await sharedTrip();
      final first = await phone.groups.addPlaceholder(trip, 'Tom');
      final second = await bens.groups.addPlaceholder(trip, 'Tom');

      await expectEqual([phone, bens, laptop]);
      expect(await phone.namesIn(trip), ['Ana', 'Ben', 'Tom', 'Tom']);

      await phone.call('remove_group_member', {'group_id': trip, 'id': second});
      await expectEqual([bens, phone, laptop]);
      expect(await phone.namesIn(trip), ['Ana', 'Ben', 'Tom']);
      expect((await memberRow(bens, first)).hasLeft, isFalse);
    });

    test('an offline rename arrives for a placeholder who was '
        'removed', () async {
      final trip = await sharedTrip();
      final tom = await phone.groups.addPlaceholder(trip, 'Tom');
      await expectEqual([phone, bens]);
      await bens.groups.renamePlaceholder(tom, 'Tommy');
      await phone.call('remove_group_member', {'group_id': trip, 'id': tom});
      await sync(phone);
      expect(await phone.namesIn(trip), ['Ana', 'Ben']);

      await expectEqual([bens, phone]);

      expect(await phone.namesIn(trip), ['Ana', 'Ben', 'Tommy']);
    });

    test('an added member is repeated after 90 days', () async {
      final trip = await sharedTrip();
      await phone.groups.addFriend(trip, cleo);
      phone.api.onSave = (request, send) async {
        await send();
        throw offline;
      };
      expect(await phone.engine.run(), SyncProblem.offline);
      phone.api.onSave = null;
      server.forgetRequestsOf(ana);
      final id = memberIdOf(groupId: trip, userId: cleo);
      await laptop.call('remove_group_member', {'group_id': trip, 'id': id});

      await expectEqual([phone, laptop, bens]);

      expect(await bens.namesIn(trip), ['Ben', 'Ana', 'Cleo']);
    });

    test('somebody leaves and comes back', () async {
      final trip = await sharedTrip();
      final id = memberIdOf(groupId: trip, userId: ben);
      for (var i = 0; i < 150; i++) {
        await spend(phone, trip);
      }
      await expectEqual([bens]);
      await bens.call('remove_group_member', {'group_id': trip, 'id': id});
      await expectEqual([bens, phone]);
      expect(await rowOf(bens, trip), isNull);
      expect(await bens.groups.watchLost().first, isEmpty);
      expect((await memberRow(phone, id)).hasLeft, isTrue);
      await bens.profiles.save(displayName: 'Benjamin');
      await sync(bens);
      expect(await phone.namesIn(trip), ['Ana']);

      await phone.groups.addFriend(trip, ben);

      final asked = <int>[];
      bens.api.onGroup = (groupId, after, send) {
        asked.add(after);
        return send();
      };
      await expectEqual([phone, bens]);
      expect(await phone.namesIn(trip), ['Ana', 'Benjamin']);
      expect(asked.first, 0, reason: 'It starts from the beginning');
      expect((await phone.group(trip)).members.last.id, id);
    });

    test('a new name or a deleted account reaches the others', () async {
      final trip = await sharedTrip();
      await phone.profiles.save(displayName: 'Ana Silva');
      await expectEqual([phone, bens]);
      expect(await bens.namesIn(trip), ['Ben', 'Ana Silva']);

      server.deleteAccount(ben);

      await expectEqual([phone]);
      final gone = (await phone.group(trip)).members.last;
      expect((gone.name, gone.hasLeft, gone.userId), (null, false, ben));
    });

    test('the owner leaves', () async {
      final trip = await sharedTrip();
      final own = memberIdOf(groupId: trip, userId: ana);
      await phone.call('remove_group_member', {'group_id': trip, 'id': own});

      await expectEqual([phone, laptop, bens]);

      expect(await rowOf(phone, trip), isNull);
      expect((await bens.group(trip)).members.first.isOwner, isTrue);
    });
  });

  group('a group that is gone', () {
    test('a change arrives for a deleted group: it goes with its changes, and '
        'the person hears how many', () async {
      final trip = await sharedTrip();
      final other = await newTrip(bens);
      await bens.groups.edit(trip, name: 'Porto');
      await bens.groups.addPlaceholder(trip, 'Tom');
      await phone.call('delete_group', {'group_id': trip});
      final lost = bens.groups.watchLost();

      await consoleOf(() => expectEqual([phone, laptop, bens]));

      expect(await rowOf(bens, trip), isNull);
      expect(await lost.first, [
        LostGroup(groupId: trip, name: 'Porto', changes: 2),
      ]);
      expect((await bens.group(other)).group.isNew, isFalse);
      await bens.groups.dismissLost(trip);
      expect(await lost.first, isEmpty);
    });

    test('a change arrives from somebody who was removed: one refused request '
        'is enough', () async {
      final trip = await sharedTrip();
      for (final name in ['Tom', 'Mia', 'Kim']) {
        await bens.groups.addPlaceholder(trip, name);
      }
      bens.api.onOverview = (send) async {
        bens.api.onOverview = null;
        final before = await send();
        // Ana is a moment later than this overview.
        await phone.call('remove_group_member', {
          'group_id': trip,
          'id': memberIdOf(groupId: trip, userId: ben),
        });
        server.requests.clear();
        return before;
      };

      await consoleOf(() => sync(bens));

      expect(server.requests, hasLength(1));
      expect(await rowOf(bens, trip), isNull);
      expect((await bens.groups.watchLost().first).single.changes, 3);
      expect(await bens.changes(), isEmpty);
    });

    test('a group that was lost twice counts both times', () async {
      final trip = await sharedTrip();
      Future<void> loseOne() async {
        await bens.groups.addPlaceholder(trip, 'Tom');
        await phone.call('remove_group_member', {
          'group_id': trip,
          'id': memberIdOf(groupId: trip, userId: ben),
        });
        await consoleOf(() => sync(bens));
      }

      await loseOne();
      await sync(phone);
      await phone.groups.addFriend(trip, ben);
      await expectEqual([phone, bens]);
      await loseOne();

      expect((await bens.groups.watchLost().first).single.changes, 2);
    });

    test('is silent when nothing waited', () async {
      final trip = await sharedTrip();
      await phone.call('delete_group', {'group_id': trip});

      await expectEqual([phone, laptop, bens]);

      expect(await bens.groups.watchLost().first, isEmpty);
    });

    test('a hidden group goes with the name of the friend', () async {
      await sync(bens);
      final friend = (await bens.database.friends.all().get()).singleWhere(
        (friend) => friend.userId == ana,
      );
      final hidden = friend.directGroupId!;
      expect((await bens.group(hidden)).group.type, GroupType.direct);
      // Something waits in it, as an expense would.
      await bens.database.noteChange(
        OutboxKind.member,
        memberIdOf(groupId: hidden, userId: ana),
        groupId: hidden,
      );
      await phone.call('remove_friend', {'id': friend.id});

      await consoleOf(() => sync(bens));

      expect(await rowOf(bens, hidden), isNull);
      expect(await bens.groups.watchLost().first, [
        LostGroup(groupId: hidden, name: 'Ana', changes: 1),
      ]);
      expect(
        [for (final row in await bens.database.friends.all().get()) row.userId],
        [cleo],
      );
    });

    test('an overview that is older than a new group does not remove '
        'it', () async {
      late final String trip;
      phone.api.onOverview = (send) async {
        phone.api.onOverview = null;
        final old = await send();
        // Another tab creates a group and sends it.
        trip = await newTrip(phone);
        expect(await phone.newEngine().run(), isNull);
        expect((await phone.group(trip)).group.isNew, isFalse);
        return old;
      };

      await sync(phone);

      expect((await phone.group(trip)).group.name, 'Lisbon');
      await expectEqual([phone, laptop]);
    });

    test('no page of it only ends the loading', () async {
      final trip = await sharedTrip();
      await phone.groups.edit(trip, name: 'Porto');
      await sync(phone);
      bens.api.onGroup = (groupId, after, send) async => null;

      await sync(bens);

      expect((await bens.group(trip)).group.name, 'Lisbon');
      bens.api.onGroup = null;
      await expectEqual([bens]);
    });
  });

  group('loading', () {
    Future<int> cursorOf(SyncDevice device, String groupId) async =>
        (await rowOf(device, groupId))!.cursor;

    test('many pages: the group is complete only after the last one', () async {
      server.pageSize = 2;
      final trip = await sharedTrip();
      for (var i = 0; i < 5; i++) {
        await spend(phone, trip);
      }
      final seen = <(int, bool)>[];
      bens.api.onGroup = (groupId, after, send) async {
        if (groupId == trip) {
          seen.add((after, (await bens.group(trip)).group.isComplete));
        }
        return send();
      };

      await sync(bens);

      // The trip has the number 2 with its two members.
      expect(seen, [(2, true), (4, false), (6, false)]);
      expect(await cursorOf(bens, trip), 7);
      expect((await bens.group(trip)).group.isComplete, isTrue);
    });

    test('goes on where it was interrupted', () async {
      server.pageSize = 2;
      final trip = await sharedTrip();
      for (var i = 0; i < 5; i++) {
        await spend(phone, trip);
      }
      final cleos = SyncDevice(server, cleo);
      await phone.groups.addFriend(trip, cleo);
      await sync(phone);
      cleos.api.onGroup = (groupId, after, send) =>
          after == 4 ? throw offline : send();

      expect(await cleos.engine.run(), SyncProblem.offline);
      final half = (await cleos.group(trip)).group;
      expect((half.name, half.isComplete), ('Lisbon', false));

      final asked = <int>[];
      cleos.api.onGroup = (groupId, after, send) {
        if (groupId == trip) asked.add(after);
        return send();
      };
      await sync(cleos);
      expect(asked, [4, 6]);
      expect((await cleos.group(trip)).group.isComplete, isTrue);
    });

    test('an incomplete group is loaded on, also when nothing has changed '
        'since', () async {
      server.pageSize = 1;
      final trip = await sharedTrip();
      await spend(phone, trip);
      await spend(phone, trip);
      const numberThen = 4;
      bens.api.onGroup = (groupId, after, send) async {
        final page = (await send())!;
        if (groupId != trip) return page;
        // Something has changed after the overview, so that the cursor reaches its number too early.
        return SyncPage(
          group: page.group,
          members: page.members,
          expenses: const [],
          settlements: const [],
          nextAfter: numberThen,
          hasMore: after != numberThen,
        );
      };
      var pages = 0;
      final onGroup = bens.api.onGroup!;
      bens.api.onGroup = (groupId, after, send) =>
          ++pages > 1 ? throw offline : onGroup(groupId, after, send);
      expect(await bens.engine.run(), SyncProblem.offline);
      expect(
        (await cursorOf(bens, trip), (await bens.group(trip)).group.isComplete),
        (4, false),
      );

      bens.api.onGroup = null;
      await sync(bens);

      expect((await bens.group(trip)).group.isComplete, isTrue);
    });

    test('nothing is asked when nothing has changed', () async {
      await sharedTrip();
      var pages = 0;
      phone.api.onGroup = (groupId, after, send) {
        pages++;
        return send();
      };

      await sync(phone);

      expect(pages, 0);
    });

    test('a pulled group and member stay out while a change of them '
        'waits', () async {
      final trip = await sharedTrip();
      final tom = await phone.groups.addPlaceholder(trip, 'Tom');
      await expectEqual([phone, bens]);
      await phone.groups.edit(trip, name: 'Porto');
      await phone.groups.renamePlaceholder(tom, 'Tommy');
      await sync(phone);
      server.writesToday[ben] = 2000;
      await bens.groups.edit(trip, name: 'Faro');
      await bens.groups.renamePlaceholder(tom, 'Thomas');

      expect(await bens.engine.run(), SyncProblem.later);

      expect((await bens.group(trip)).group.name, 'Faro');
      expect(await bens.namesIn(trip), ['Ben', 'Ana', 'Thomas']);
      server.writesToday[ben] = 0;
      await expectEqual([bens, phone]);
      expect((await phone.group(trip)).group.name, 'Faro');
      expect(await phone.namesIn(trip), ['Ana', 'Ben', 'Thomas']);
    });

    test('a page that is older than an answer changes nothing back', () async {
      final trip = await sharedTrip();
      await bens.groups.addPlaceholder(trip, 'Mia');
      await sync(bens);
      phone.api.onGroup = (groupId, after, send) async {
        phone.api.onGroup = null;
        final old = await send();
        // Another tab renames the group and has the answer, but not the page that follows it.
        await phone.groups.edit(trip, name: 'Porto');
        phone.api.onGroup = (groupId, after, send) => throw offline;
        expect(await phone.newEngine().run(), SyncProblem.offline);
        return old;
      };

      expect(await phone.engine.run(), isNull);

      expect((await phone.group(trip)).group.name, 'Porto');
      phone.api.onGroup = null;
      await expectEqual([phone, bens]);
    });

    test('nor does it take back the number of a row whose next change '
        'waits', () async {
      final trip = await sharedTrip();
      await bens.groups.addPlaceholder(trip, 'Mia');
      await sync(bens);
      phone.api.onGroup = (groupId, after, send) async {
        final old = await send();
        phone.api.onGroup = (groupId, after, send) => throw offline;
        await phone.groups.edit(trip, name: 'Porto');
        expect(await phone.newEngine().run(), SyncProblem.offline);
        await phone.groups.edit(trip, name: 'Faro');
        phone.api.onSave = (request, send) => throw offline;
        return old;
      };

      expect(await phone.engine.run(), SyncProblem.offline);

      expect((await rowOf(phone, trip))!.rev, 4);
      goOnline(phone);
      await expectEqual([phone, bens]);
      expect((await bens.group(trip)).group.name, 'Faro');
    });

    test('a page does not count when another tab has moved the cursor '
        'since', () async {
      server.pageSize = 1;
      final trip = await sharedTrip();
      for (var i = 0; i < 4; i++) {
        await spend(bens, trip);
      }
      final asked = <int>[];
      phone.api.onGroup = (groupId, after, send) async {
        final page = await send();
        asked.add(after);
        if (asked.length == 1) expect(await phone.newEngine().run(), isNull);
        return page;
      };

      await sync(phone);

      expect(await cursorOf(phone, trip), 6);
      expect((await phone.group(trip)).group.isComplete, isTrue);
      expect(asked.last, 6);
    });

    test('a group that this app cannot read does not keep out the '
        'others', () async {
      final trips = {
        await newTrip(phone, friends: {ben}),
        await newTrip(phone, friends: {ben}),
      };
      await sync(phone);
      String? unreadable;
      bens.api.onGroup = (groupId, after, send) async {
        final page = await send();
        // The one that is asked first.
        unreadable ??= groupId;
        if (groupId == unreadable) page!.group['type'] = 'festival';
        return page;
      };

      final console = await consoleOf(
        () async => expect(await bens.engine.run(), SyncProblem.later),
      );

      expect(console, contains('[unknown_answer]'));
      expect(await rowOf(bens, unreadable!), isNull);
      final other = trips.singleWhere((id) => id != unreadable);
      expect((await bens.group(other)).group.isComplete, isTrue);
      bens.api.onGroup = null;
      await expectEqual([bens]);
    });

    test('the page of another group does not count', () async {
      final trip = await newTrip(phone, friends: {ben});
      await sync(phone);
      bens.api.onGroup = (groupId, after, send) async {
        final page = await send();
        page!.group['id'] = const Uuid().v4();
        return page;
      };

      await consoleOf(
        () async => expect(await bens.engine.run(), SyncProblem.later),
      );

      expect(await rowOf(bens, trip), isNull);
    });
  });

  group('friends and requests', () {
    test('are replaced as a whole', () async {
      final request = await phone.call('request_friend', {
        'email': 'lena@example.com',
      });
      expect(request.result, SyncResult.ok);
      const dan = 'da000000-0000-4000-8000-00000000000a';
      final dans = SyncDevice(server, dan);
      await dans.engine.run();
      await dans.call('request_friend', {'email': server.emailOf(ana)});
      await sync(phone);

      final requests = await phone.database.friendRequests.all().get();
      expect(
        {for (final row in requests) (row.isIncoming, row.email, row.userId)},
        {(false, 'lena@example.com', null), (true, null, dan)},
      );
      final friends = await phone.database.friends.all().get();
      expect(
        {for (final row in friends) (row.userId, row.name)},
        {(ben, 'Ben'), (cleo, 'Cleo')},
      );

      await phone.call('answer_friend_request', {
        'id': requests.singleWhere((row) => row.isIncoming).id,
        'accept': true,
      });
      await sync(phone);
      expect(
        [
          for (final row in await phone.database.friendRequests.all().get())
            row.isIncoming,
        ],
        [false],
      );
      expect(await phone.database.friends.count().getSingle(), 3);
    });

    test('nothing is written when they are the same', () async {
      await sync(phone);
      var updates = 0;
      final watched = phone.database.tableUpdates().listen((tables) {
        updates += tables
            .where(
              (update) =>
                  update.table.startsWith('friend') ||
                  update.table.startsWith('group'),
            )
            .length;
      });
      addTearDown(watched.cancel);

      await sync(phone);
      await pumpEventQueue();

      expect(updates, 0);
    });
  });

  group('"Discard"', () {
    /// The server refuses every change for a while.
    Future<void> reject(SyncDevice device, String key) async {
      device.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT409', key);
      await consoleOf(() => sync(device));
      device.api.onSave = null;
    }

    test('of a group that the server never had takes everything in it '
        'along', () async {
      final trip = await phone.groups.create(
        name: 'Lisbon',
        type: GroupType.trip,
        currency: 'EUR',
        friendIds: {ben},
        placeholders: ['Tom'],
      );
      final other = await newTrip(phone, friends: {ben});
      goOffline(phone);
      expect(await phone.engine.run(), SyncProblem.offline);
      phone.api
        ..onOverview = null
        ..onSave = (request, send) => request.payload['id'] == trip
            ? throw SyncFailure.ofServer('PT409', 'too_many_groups')
            : throw offline;
      await consoleOf(phone.engine.run);
      goOnline(phone);

      expect(await phone.engine.countDependent(OutboxKind.group, trip), 2);
      await phone.engine.discard(OutboxKind.group, trip);

      expect(await rowOf(phone, trip), isNull);
      expect(
        {for (final change in await phone.changes()) change.groupId},
        {other},
      );
      // The person wanted this: nobody has to tell them.
      expect(await phone.groups.watchLost().first, isEmpty);
      await expectEqual([phone, bens]);
      expect(server.requests.map((request) => request.payload['id']), [
        other,
        memberIdOf(groupId: other, userId: ben),
      ]);
    });

    test('of a member that the server never had', () async {
      final trip = await sharedTrip();
      final id = await phone.groups.addFriend(trip, cleo);
      await reject(phone, 'group_full');
      final before = (await phone.group(trip)).members.last;
      expect((before.isWaiting, before.rejected?.error), (false, 'group_full'));

      expect(await phone.engine.countDependent(OutboxKind.member, id), 0);
      await phone.engine.discard(OutboxKind.member, id);

      expect(await phone.namesIn(trip), ['Ana', 'Ben']);
      expect((await phone.group(trip)).group.isComplete, isTrue);
      await expectEqual([phone]);
    });

    test('of a new name brings back what the others see', () async {
      final trip = await sharedTrip();
      final tom = await phone.groups.addPlaceholder(trip, 'Tom');
      await expectEqual([phone, bens]);
      await phone.groups.edit(trip, name: 'Refused');
      await phone.groups.renamePlaceholder(tom, 'Refused');
      await reject(phone, 'invalid_payload');

      goOffline(phone);
      expect(await phone.engine.countDependent(OutboxKind.group, trip), 0);
      await phone.engine.discard(OutboxKind.group, trip);
      expect(await phone.engine.run(), SyncProblem.offline);
      // Until then, the group shows no amounts.
      final group = (await phone.group(trip)).group;
      expect((group.isComplete, group.rejected.length), (false, 1));
      // The version of the server can have come with any page.
      expect((await rowOf(phone, trip))!.cursor, 0);

      goOnline(phone);
      await phone.engine.discard(OutboxKind.member, tom);
      await expectEqual([phone]);
      expect((await phone.group(trip)).group.name, 'Lisbon');
      expect(await phone.namesIn(trip), ['Ana', 'Ben', 'Tom']);
    });

    test('of a member that somebody else has added in the meantime keeps '
        'them', () async {
      final trip = await sharedTrip();
      final id = await phone.groups.addFriend(trip, cleo);
      await reject(phone, 'group_full');
      await bens.groups.addFriend(trip, cleo);
      await sync(bens);
      await sync(phone);
      // The pulled row was kept out, but the device knows that there is one.
      expect((await memberRow(phone, id)).rev, isNotNull);

      await phone.engine.discard(OutboxKind.member, id);

      await expectEqual([phone, bens]);
      expect(await phone.namesIn(trip), ['Ana', 'Ben', 'Cleo']);
    });
  });

  group('a backup is restored (new epoch)', () {
    test('everything is loaded again, and what is not on the server '
        'goes', () async {
      final trip = await sharedTrip();
      final restore = server.backup();
      await phone.groups.edit(trip, name: 'Porto');
      final later = await newTrip(phone, friends: {ben});
      await expectEqual([phone, bens, laptop]);

      restore();

      await expectEqual([phone, bens, laptop]);
      expect((await bens.group(trip)).group.name, 'Lisbon');
      expect(await rowOf(bens, later), isNull);
      expect(await bens.groups.watchLost().first, isEmpty);
    });

    test('a group and a member that stayed for a waiting change are sent like '
        'new ones, with all keys', () async {
      final restore = server.backup();
      final trip = await phone.groups.create(
        name: 'Lisbon',
        type: GroupType.trip,
        currency: 'EUR',
        simplifyDebts: true,
        friendIds: {ben},
      );
      await expectEqual([phone, bens]);
      goOffline(phone);
      final tom = await phone.groups.addPlaceholder(trip, 'Tom');
      restore();
      server.requests.clear();
      goOnline(phone);

      await expectEqual([phone, laptop]);

      expect(
        [for (final request in server.requests) request.payload],
        [
          {
            'id': trip,
            'name': 'Lisbon',
            'type': 'trip',
            'default_currency': 'EUR',
            'simplify_debts': true,
          },
          {'group_id': trip, 'id': tom, 'placeholder_name': 'Tom'},
        ],
      );
      // No waiting change needed Ben.
      expect(await laptop.namesIn(trip), ['Ana', 'Tom']);
    });

    test('a new name for a group that is not in the backup creates it '
        'again', () async {
      final restore = server.backup();
      final trip = await newTrip(phone, friends: {ben});
      await expectEqual([phone, bens]);
      await phone.groups.edit(trip, name: 'Porto');
      expect((await phone.changes()).single.fields, {'name': 'Porto'});
      restore();

      await expectEqual([phone, laptop]);

      final group = (await laptop.group(trip)).group;
      expect(
        (group.name, group.type, group.currency),
        ('Porto', GroupType.trip, 'EUR'),
      );
    });

    test('a member who stayed for a waiting change and is not in the backup is '
        'sent again', () async {
      final trip = await sharedTrip();
      // The state after the numbers are forgotten: a waiting expense names Tom.
      const tom = '70a00000-0000-4000-8000-00000000000b';
      await phone.database
          .into(phone.database.groupMembers)
          .insert(
            GroupMembersCompanion.insert(
              id: tom,
              groupId: trip,
              name: const Value('Tom'),
            ),
          );
      await phone.database
          .update(phone.database.groups)
          .write(const GroupsCompanion(isComplete: Value(false)));

      await expectEqual([phone, bens]);

      expect(server.requests.single.payload, {
        'group_id': trip,
        'id': tom,
        'placeholder_name': 'Tom',
      });
    });

    test('a group that is still there is loaded before anything is '
        'sent', () async {
      final trip = await sharedTrip();
      final restore = server.backup();
      await bens.groups.edit(trip, simplifyDebts: true);
      await sync(bens);
      await phone.groups.edit(trip, name: 'Porto');
      restore();
      await bens.groups.edit(trip, type: GroupType.home);
      await sync(bens);
      server.requests.clear();

      // The connection breaks just when the device has forgotten the old numbers.
      phone.api.onGroup = (groupId, after, send) => throw offline;
      expect(await phone.engine.run(), SyncProblem.offline);
      expect(server.requests, isEmpty);
      final half = (await phone.group(trip)).group;
      expect((half.name, half.isComplete), ('Porto', false));
      expect(await phone.namesIn(trip), ['Ana']);
      phone.api.onGroup = null;
      // One run loads it and sends the change.
      await sync(phone);
      expect(await phone.changes(), isEmpty);
      await expectEqual([phone, bens]);

      expect(server.requests.single.payload, {'id': trip, 'name': 'Porto'});
      final group = (await bens.group(trip)).group;
      expect(
        (group.name, group.type, group.simplifyDebts),
        ('Porto', GroupType.home, false),
      );
    });

    test('a hidden group cannot be sent: it goes with its changes', () async {
      const dan = 'da000000-0000-4000-8000-00000000000a';
      server.profileOf(dan)['display_name'] = 'Dan';
      final restore = server.backup();
      server.befriend(ana, dan);
      await sync(phone);
      final friends = await phone.database.friends.all().get();
      final hidden = friends
          .singleWhere((friend) => friend.userId == dan)
          .directGroupId!;
      await phone.database.noteChange(
        OutboxKind.member,
        memberIdOf(groupId: hidden, userId: dan),
        groupId: hidden,
      );
      restore();

      await expectEqual([phone]);

      expect(await phone.groups.watchLost().first, [
        LostGroup(groupId: hidden, name: 'Dan', changes: 1),
      ]);
    });

    test('the answer to a change from before does not count', () async {
      final trip = await sharedTrip();
      final restore = server.backup();
      for (var i = 0; i < 9; i++) {
        await spend(bens, trip);
      }
      await phone.groups.edit(trip, name: 'Porto');
      phone.api.onSave = (request, send) async {
        phone.api.onSave = null;
        final answer = await send();
        restore();
        expect(await phone.newEngine().run(), isNull);
        return answer;
      };

      expect(await phone.engine.run(), SyncProblem.later);

      expect((await rowOf(phone, trip))!.rev, 3);
      await expectEqual([phone, bens]);
      expect((await bens.group(trip)).group.name, 'Porto');
    });

    test('a page from before does not count', () async {
      final trip = await sharedTrip();
      final restore = server.backup();
      for (var i = 0; i < 9; i++) {
        await spend(bens, trip);
      }
      phone.api.onGroup = (groupId, after, send) async {
        phone.api.onGroup = null;
        final page = await send();
        restore();
        // Another tab hears of it first.
        expect(await phone.newEngine().run(), isNull);
        return page;
      };

      expect(await phone.engine.run(), SyncProblem.later);

      expect((await rowOf(phone, trip))!.rev, 2);
      await expectEqual([phone]);
    });
  });

  test('the data of a browser was copied to another computer, so two devices '
      'have one device id', () async {
    final trip = await sharedTrip();
    final state = await phone.database.syncState.all().getSingle();
    // The copy has made far more changes than a jump ahead can pass.
    await laptop.connection.save(
      SyncRequest(
        function: 'save_group',
        opId: const Uuid().v4(),
        deviceId: state.deviceId,
        seq: 50000000,
        payload: {'id': trip, 'name': 'Copy'},
      ),
    );
    server.requests.clear();
    await phone.groups.edit(trip, name: 'Porto');

    await expectEqual([phone, laptop, bens]);

    expect((await bens.group(trip)).group.name, 'Porto');
    expect(server.requests, hasLength(3));
    final after = await phone.database.syncState.all().getSingle();
    expect(after.deviceId, isNot(state.deviceId));
    expect(server.requests.last.deviceId, after.deviceId);
    expect({for (final request in server.requests) request.opId}, hasLength(3));
  });

  test('the owner\'s account is disabled: nothing changes for the '
      'group', () async {
    final trip = await sharedTrip();
    server.profileOf(ana)['status'] = 'disabled';
    await phone.groups.edit(trip, name: 'Waiting');
    await bens.groups.edit(trip, simplifyDebts: true);

    expect(await phone.engine.run(), SyncProblem.accountDisabled);
    await expectEqual([bens]);

    expect((await phone.group(trip)).group.waiting, 1);
    server.profileOf(ana)['status'] = 'active';
    await expectEqual([phone, bens]);
    expect((await bens.group(trip)).group.name, 'Waiting');
  });
}

/// The number that the group [groupId] has at the server.
int numberOf(FakeSyncServer server, String groupId) =>
    (server.pageOf(ana, groupId)!['group']! as Json)['rev']! as int;
