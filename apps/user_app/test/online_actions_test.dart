import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/online_calls.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_runner.dart';
import 'package:user_app/features/expenses/data/expense_repository.dart';
import 'package:user_app/features/friends/data/friend_actions.dart';
import 'package:user_app/features/groups/data/group_actions.dart';
import 'package:user_app/features/groups/domain/group.dart';

import 'support/console.dart';
import 'support/fake_sync_server.dart';
import 'support/sync_device.dart';
import 'support/sync_steps.dart';

const done = OnlineDone();
OnlineRefused refused(String key) => OnlineRefused(key);

/// What works only with a connection (docs/SYNC_CONTRACT.md, "Online only").
void main() {
  late FakeSyncServer server;
  late SyncDevice phone;
  late SyncDevice bens;
  late GroupActions groups;
  late FriendActions friends;
  late String trip;
  late String anaHere;
  late String benHere;
  late String tom;

  OnlineCalls callsOf(SyncDevice device) {
    final runner = SyncRunner(
      database: device.database,
      api: device.api,
      ownerId: device.userId,
    );
    addTearDown(runner.dispose);
    return OnlineCalls(device.database, device.api, runner);
  }

  setUp(() async {
    server = serverWithFriends();
    phone = SyncDevice(server, ana);
    bens = SyncDevice(server, ben);
    await sync(phone);
    trip = await newTrip(phone, friends: {ben});
    tom = await phone.groups.addPlaceholder(trip, 'Tom');
    anaHere = memberOf(trip, ana);
    benHere = memberOf(trip, ben);
    await expectEqual([phone, bens]);
    final calls = callsOf(phone);
    groups = GroupActions(calls, phone.groups);
    friends = FriendActions(calls);
    server.requests.clear();
  });

  List<String> sent() => [
    for (final request in server.requests) request.function,
  ];

  group('the call', () {
    test('sends everything that waits first, and brings the result', () async {
      await phone.groups.edit(trip, name: 'Porto');

      expect(await groups.removeMember(trip, tom), done);

      expect(sent(), ['save_group', 'remove_group_member']);
      expect(await phone.namesIn(trip), ['Ana', 'Ben']);
    });

    test('without a connection does nothing', () async {
      goOffline(phone);

      expect(await groups.removeMember(trip, tom), isA<OnlineNoAnswer>());

      expect(sent(), isEmpty);
      goOnline(phone);
      await expectEqual([phone]);
      expect(await phone.namesIn(trip), contains('Tom'));
    });

    test('does not start while something cannot be sent', () async {
      await phone.groups.edit(trip, name: 'Porto');
      server.writesToday[ana] = 2000;

      expect(await groups.removeMember(trip, tom), isA<OnlineNotReady>());

      expect(sent().toSet(), {'save_group'});
    });

    test('is repeated with the same operation when the answer is '
        'lost', () async {
      var count = 0;
      phone.api.onSave = (request, send) async {
        final answer = await send();
        return ++count == 1 ? throw offline : answer;
      };

      expect(await groups.removeMember(trip, tom), done);

      final [first, second] = server.requests;
      expect(second.opId, first.opId);
      expect(second.seq, first.seq);
    });

    test('that never gets an answer says so, and the next sync shows what '
        'happened', () async {
      phone.api.onSave = (request, send) async {
        await send();
        throw offline;
      };

      expect(await groups.removeMember(trip, tom), isA<OnlineNoAnswer>());

      goOnline(phone);
      await expectEqual([phone]);
      expect(await phone.namesIn(trip), ['Ana', 'Ben']);
    });

    for (final (seq, late) in [(900000, 1), (90000000, 2)]) {
      test('with an older number than another copy of this device, which has '
          'reached $seq, is not done, but works after $late late '
          'answers', () async {
        final state = await phone.database
            .select(phone.database.syncState)
            .getSingle();
        await phone.connection.save(
          SyncRequest(
            function: 'save_group_member',
            opId: ExpenseRepository.newId(),
            deviceId: state.deviceId,
            seq: seq,
            payload: {'group_id': trip, 'id': tom, 'placeholder_name': 'Tim'},
          ),
        );

        for (var i = 0; i < late; i++) {
          expect(
            await groups.removeMember(trip, tom),
            refused(OnlineRefused.stale),
          );
          // The person sees what has changed in the meantime before they try it again.
          expect(await phone.namesIn(trip), ['Ana', 'Ben', 'Tim']);
        }

        expect(await groups.removeMember(trip, tom), done);
        expect(await phone.namesIn(trip), ['Ana', 'Ben']);
        await expectEqual([phone, bens]);
      });
    }

    test('that works before the connection is gone says that the device does '
        'not show it yet', () async {
      phone.api.onSave = (request, send) async {
        final answer = await send();
        goOffline(phone);
        return answer;
      };

      expect(
        await groups.leave(trip),
        allOf(const OnlineDone(isShown: false), isNot(done)),
      );
      expect(await phone.groups.watch(trip).first, isNotNull);

      goOnline(phone);
      await sync(phone);
      expect(await phone.groups.watch(trip).first, isNull);
    });

    test('after "daily_limit" is not tried again', () async {
      server.writesToday[ana] = 2000;

      expect(await groups.removeMember(trip, tom), refused('daily_limit'));

      expect(sent(), hasLength(1));
    });

    test('of somebody who is not signed in, or whose account is disabled, says '
        'why', () async {
      server.profileOf(ana)['status'] = 'disabled';
      expect(await groups.leave(trip), refused('account_disabled'));

      phone.connection.signedIn = null;
      expect(await groups.leave(trip), refused('not_signed_in'));
      expect(sent(), isEmpty);
    });

    test('that finds the account disabled in the middle says so', () async {
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT403', 'account_disabled');
      expect(await groups.removeMember(trip, tom), refused('account_disabled'));
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT401', 'not_signed_in');
      expect(await groups.removeMember(trip, tom), refused('not_signed_in'));
    });
  });

  group('groups', () {
    test('leaving takes the group from the device', () async {
      expect(await groups.leave(trip), done);

      expect(await phone.groups.watch(trip).first, isNull);
      expect(await groups.leave(trip), done);
      await expectEqual([phone, bens]);
    });

    test('leaving counts as done when it has happened already', () async {
      final calls = callsOf(bens);
      final bensGroups = GroupActions(calls, bens.groups);
      bens.api.onSave = (request, send) async {
        // The first answer got lost, and the server does not remember it.
        await phone.call('remove_group_member', {
          'group_id': trip,
          'id': benHere,
        });
        return send();
      };

      expect(await bensGroups.leave(trip), done);
      expect(await bens.groups.watch(trip).first, isNull);
    });

    test('nobody leaves with an open balance, a debt in a circle, or '
        'something that is not saved', () async {
      Future<void> expectStays(
        LeaveProblem problem,
        OnlineResult result,
      ) async {
        expect((await phone.group(trip)).leaveProblemOf(anaHere), problem);
        expect(await groups.leave(trip), result);
        expect(sent(), isNot(contains('remove_group_member')));
      }

      final first = await spend(phone, trip, payer: anaHere, among: {benHere});
      await sync(phone);
      await expectStays(
        LeaveProblem.openBalance,
        refused('member_has_balance'),
      );

      // Everybody has a balance of zero now, but still owes somebody.
      await spend(phone, trip, payer: benHere, among: {tom});
      await spend(phone, trip, payer: tom, among: {anaHere});
      await sync(phone);
      expect((await phone.netsIn(trip))!.values, everyElement(0));
      await expectStays(
        LeaveProblem.openBalance,
        refused('member_has_balance'),
      );
      await phone.groups.edit(trip, simplifyDebts: true);
      await sync(phone);
      expect((await phone.group(trip)).leaveProblemOf(anaHere), isNull);

      final mia = await phone.groups.addPlaceholder(trip, 'Mia');
      expect(
        (await phone.group(trip)).leaveProblemOf(anaHere),
        LeaveProblem.unsavedChanges,
      );
      await sync(phone);
      await bens.engine.run();
      await phone.groups.renamePlaceholder(mia, 'Maria');
      phone.api.onSave = (request, send) =>
          request.function == 'save_group_member'
          ? throw SyncFailure.ofServer('PT409', 'group_full')
          : send();
      await consoleOf(() => sync(phone));
      await expectStays(
        LeaveProblem.unsavedChanges,
        refused(OnlineRefused.unsavedChanges),
      );
      expect(first, isNotEmpty);
    });

    test('the server has the last word about the balance', () async {
      phone.api.onSave = (request, send) async {
        // Somebody was faster.
        await spend(bens, trip, payer: benHere, among: {anaHere});
        await sync(bens);
        return send();
      };

      expect(await groups.leave(trip), refused('member_has_balance'));

      expect((await phone.netsIn(trip))![anaHere], -3000);
    });

    test('only the owner removes somebody, and whoever is out already is '
        'fine', () async {
      final calls = callsOf(bens);
      final bensGroups = GroupActions(calls, bens.groups);
      expect(await bensGroups.removeMember(trip, tom), refused('not_owner'));

      phone.api.onSave = (request, send) async {
        await phone.connection.save(
          SyncRequest(
            function: request.function,
            opId: ExpenseRepository.newId(),
            deviceId: ExpenseRepository.newId(),
            seq: 1,
            payload: request.payload,
          ),
        );
        return send();
      };
      expect(await groups.removeMember(trip, tom), done);
      expect(await bensGroups.delete(trip), refused('not_owner'));
    });

    test('the owner deletes a group, also with open balances', () async {
      await spend(phone, trip, payer: anaHere, among: {benHere});

      expect(await groups.delete(trip), done);

      expect(await phone.groups.watch(trip).first, isNull);
      expect(await groups.delete(trip), done);
      expect(await groups.removeMember(trip, tom), refused('not_a_member'));
      expect(await groups.changeCurrency(trip, 'INR'), refused('not_a_member'));
    });

    test('a group that the server has rejected cannot be deleted, only '
        'discarded', () async {
      final porto = await newTrip(phone);
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT409', 'too_many_groups');
      await consoleOf(() => sync(phone));

      expect(await groups.delete(porto), refused(OnlineRefused.unsavedChanges));
      expect(sent(), isEmpty);
    });

    test('the currency changes on the device while the group is new, then '
        'online, and not with an amount in it', () async {
      goOffline(phone);
      final porto = await newTrip(phone);
      expect(await groups.changeCurrency(porto, 'INR'), done);
      goOnline(phone);
      await expectEqual([phone]);
      expect((await phone.group(porto)).group.currency, 'INR');

      expect(await groups.changeCurrency(porto, 'USD'), done);
      expect((await phone.group(porto)).group.currency, 'USD');
      expect(server.requests.last.payload, {
        'id': porto,
        'default_currency': 'USD',
      });

      final me = memberOf(porto, ana);
      await spend(phone, porto, payer: me, among: {me}, currency: 'USD');
      expect(
        await groups.changeCurrency(porto, 'EUR'),
        refused('currency_locked'),
      );

      goOffline(phone);
      final faro = await newTrip(phone);
      final here = memberOf(faro, ana);
      await spend(phone, faro, payer: here, among: {here});
      expect(
        await groups.changeCurrency(faro, 'USD'),
        refused('currency_locked'),
      );
    });

    test('a hidden group changes its currency too', () async {
      final hidden = (await phone.friends.watch(ben).first)!.directGroupId!;

      expect(await groups.changeCurrency(hidden, 'INR'), done);

      await expectEqual([phone, bens]);
      expect((await bens.group(hidden)).group.currency, 'INR');
    });
  });

  group('friends', () {
    const dan = 'da000000-0000-4000-8000-00000000000a';
    late SyncDevice dans;
    late FriendActions dansFriends;

    setUp(() async {
      server.profileOf(dan)['display_name'] = 'Dan';
      dans = SyncDevice(server, dan);
      dansFriends = FriendActions(callsOf(dans));
      await sync(dans);
    });

    Future<String> askDan() async {
      expect(
        await friends.request(' ${server.emailOf(dan).toUpperCase()} '),
        done,
      );
      await sync(dans);
      return (await dans.friends.watchRequests().first).incoming.single.id;
    }

    test('ask, accept, remove', () async {
      final id = await askDan();
      expect(
        (await phone.friends.watchRequests().first).outgoing.single.id,
        id,
      );

      expect(await dansFriends.accept(id), done);
      expect((await dans.friends.watch(ana).first)!.friendshipId, id);

      expect(await friends.remove(id), done);
      expect(await phone.friends.watch(dan).first, isNull);
      expect(await friends.remove(id), done, reason: 'It is over already');
      await expectEqual([phone, dans]);
    });

    test('a request that is not open any more cannot be accepted', () async {
      final id = await askDan();
      expect(await friends.withdraw(id), done);
      expect((await phone.friends.watchRequests().first).outgoing, isEmpty);

      expect(await dansFriends.accept(id), refused(OnlineRefused.gone));
      expect(await dansFriends.decline(id), done);
      expect((await dans.friends.watchRequests().first).incoming, isEmpty);
    });

    test('nobody sees that a request was declined', () async {
      final id = await askDan();

      expect(await dansFriends.decline(id), done);

      expect((await dans.friends.watchRequests().first).incoming, isEmpty);
      await sync(phone);
      expect(
        (await phone.friends.watchRequests().first).outgoing.single.id,
        id,
      );
    });

    test('friends with something open stay friends', () async {
      final friend = (await phone.friends.watch(ben).first)!;
      final hidden = friend.directGroupId!;
      await spend(
        phone,
        hidden,
        payer: memberOf(hidden, ana),
        among: {memberOf(hidden, ben)},
      );

      expect(
        await friends.remove(friend.friendshipId!),
        refused('member_has_balance'),
      );
    });

    test('the own address and no address at all are refused', () async {
      expect(
        await friends.request(server.emailOf(ana)),
        refused('invalid_payload'),
      );
      await expectLater(friends.request('lena'), throwsArgumentError);
    });
  });
}
