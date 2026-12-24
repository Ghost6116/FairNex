import 'package:expense_core/expense_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/features/friends/domain/friend.dart';
import 'package:user_app/features/groups/domain/group_type.dart';

import 'support/fake_sync_server.dart';
import 'support/sync_device.dart';
import 'support/sync_steps.dart';

void main() {
  late FakeSyncServer server;
  late SyncDevice phone;

  setUp(() async {
    server = serverWithFriends();
    phone = SyncDevice(server, ana);
    await sync(phone);
  });

  Money eur(int minor) => Money(minor, 'EUR');
  Future<List<Friend>> all() => phone.friends.watchAll().first;
  Future<Friend> withBen() async => (await phone.friends.watch(ben).first)!;

  test('friends come by name, and are settled up at first', () async {
    final [first, second] = await all();

    expect((first.name, second.name), ('Ben', 'Cleo'));
    expect(first.balances, isEmpty);
    expect((first.isPartial, first.isAccountDeleted), (false, false));
    final [hidden] = first.groups;
    expect(hidden.groupId, first.directGroupId);
    expect((hidden.type, hidden.name), (GroupType.direct, null));
    expect((hidden.memberCount, hidden.balance), (2, eur(0)));
    expect(await phone.friends.watch(ana).first, isNull);
  });

  test('the balance with a friend adds up all groups, by currency', () async {
    final trip = await newTrip(phone, friends: {ben, cleo});
    final [anaHere, benHere, cleoHere] = [
      for (final user in [ana, ben, cleo]) memberOf(trip, user),
    ];
    await spend(
      phone,
      trip,
      payer: anaHere,
      among: {anaHere, benHere, cleoHere},
    );
    final hidden = (await withBen()).directGroupId!;
    await spend(
      phone,
      hidden,
      payer: memberOf(hidden, ben),
      among: {memberOf(hidden, ana)},
      amount: 400,
    );
    final usa = await newTrip(phone, friends: {ben});
    await phone.groups.changeCurrencyOfNew(usa, 'USD');
    await spend(
      phone,
      usa,
      payer: memberOf(usa, ben),
      among: {memberOf(usa, ana)},
      amount: 50,
      currency: 'USD',
    );

    final friend = await withBen();

    expect(friend.balances, [eur(600), Money(-50, 'USD')]);
    expect(
      {for (final group in friend.groups) group.groupId: group.balance},
      {trip: eur(1000), hidden: eur(-400), usa: Money(-50, 'USD')},
    );
    expect((await phone.friends.watch(cleo).first)!.balances, [eur(1000)]);
  });

  test('"simplify" decides who owes whom', () async {
    final trip = await newTrip(phone, friends: {ben, cleo});
    final [anaHere, benHere, cleoHere] = [
      for (final user in [ana, ben, cleo]) memberOf(trip, user),
    ];
    await spend(phone, trip, payer: anaHere, among: {benHere});
    await spend(phone, trip, payer: benHere, among: {cleoHere});
    expect((await withBen()).balances, [eur(3000)]);

    await phone.groups.edit(trip, simplifyDebts: true);

    expect((await withBen()).balances, isEmpty);
    expect((await phone.friends.watch(cleo).first)!.balances, [eur(3000)]);
  });

  test('while a shared group loads, there is no balance', () async {
    final bens = SyncDevice(server, ben);
    await sync(bens);
    final trip = await newTrip(bens, friends: {ana});
    final here = memberOf(trip, ben);
    for (var i = 1; i <= 2; i++) {
      await spend(bens, trip, payer: here, among: {memberOf(trip, ana)});
    }
    await sync(bens);
    server.pageSize = 1;
    phone.api.onGroup = (groupId, after, send) =>
        groupId == trip && after > 0 ? throw offline : send();
    await phone.engine.run();

    final friend = await withBen();
    expect(friend.balances, isNull);
    expect(friend.isPartial, isFalse);
    expect(
      friend.groups.singleWhere((group) => group.groupId == trip).isComplete,
      isFalse,
    );
    // The first page has brought all people of the group, and Cleo is none of them.
    expect((await phone.friends.watch(cleo).first)!.balances, isEmpty);

    goOnline(phone);
    await sync(phone);
    expect((await withBen()).balances, [eur(-6000)]);
  });

  test('while a shared group is missing, nobody is settled up', () async {
    final trip = await newTrip(phone, friends: {ben});
    await sync(phone);
    final laptop = SyncDevice(server, ana);
    laptop.api.onGroup = (groupId, after, send) =>
        groupId == trip ? throw offline : send();
    await laptop.engine.run();

    final friend = (await laptop.friends.watch(ben).first)!;
    expect((friend.balances, friend.isPartial), (null, false));

    goOnline(laptop);
    await sync(laptop);
    expect((await laptop.friends.watch(ben).first)!.balances, isEmpty);
  });

  test('a friendship can arrive before its hidden group', () async {
    const dan = 'da000000-0000-4000-8000-00000000000a';
    server.befriend(ana, dan);
    phone.api.onGroup = (groupId, after, send) => throw offline;
    await phone.engine.run();

    expect((await phone.friends.watch(dan).first)!.balances, isNull);
  });

  test('a friend who has left a group with nothing open is not in it any '
      'more', () async {
    final trip = await newTrip(phone, friends: {ben});
    await sync(phone);
    await phone.call('remove_group_member', {
      'group_id': trip,
      'id': memberOf(trip, ben),
    });
    await sync(phone);

    expect((await withBen()).groups.single.type, GroupType.direct);
  });

  test('a friend who has left a group still counts while it loads', () async {
    final trip = await newTrip(phone, friends: {ben});
    final tom = await phone.groups.addPlaceholder(trip, 'Tom');
    await sync(phone);
    await phone.call('remove_group_member', {
      'group_id': trip,
      'id': memberOf(trip, ben),
    });
    for (var i = 0; i < 2; i++) {
      await spend(phone, trip, payer: memberOf(trip, ana), among: {tom});
    }
    await sync(phone);
    server.pageSize = 1;
    final laptop = SyncDevice(server, ana);
    laptop.api.onGroup = (groupId, after, send) =>
        groupId == trip && after > 0 ? throw offline : send();
    await laptop.engine.run();

    Future<Friend> onLaptop() async => (await laptop.friends.watch(ben).first)!;
    expect((await onLaptop()).groups.map((g) => g.groupId), contains(trip));
    expect((await onLaptop()).balances, isNull);

    goOnline(laptop);
    await sync(laptop);
    expect((await onLaptop()).groups, hasLength(1));
    expect((await onLaptop()).balances, isEmpty);
  });

  test('a friend who has left with debts in a circle still has '
      'them', () async {
    final trip = await newTrip(phone, friends: {ben});
    final tom = await phone.groups.addPlaceholder(trip, 'Tom');
    final [anaHere, benHere] = [memberOf(trip, ana), memberOf(trip, ben)];
    await spend(phone, trip, payer: anaHere, among: {benHere});
    await spend(phone, trip, payer: benHere, among: {tom});
    await spend(phone, trip, payer: tom, among: {anaHere});
    await sync(phone);
    // Everybody has a balance of zero, so the server lets him go.
    await phone.call('remove_group_member', {'group_id': trip, 'id': benHere});
    await sync(phone);

    expect((await withBen()).balances, [eur(3000)]);

    await phone.groups.edit(trip, simplifyDebts: true);
    expect((await withBen()).balances, isEmpty);
    expect((await withBen()).groups, hasLength(1));
  });

  test('while the hidden group with somebody who deleted the account loads '
      'again after a restored backup, they are not in the list', () async {
    final hidden = (await withBen()).directGroupId!;
    final me = memberOf(hidden, ana);
    await spend(phone, hidden, payer: me, among: {memberOf(hidden, ben)});
    await sync(phone);
    server.deleteAccount(ben);
    await sync(phone);
    Future<List<String>> names() async => [
      for (final friend in await all()) friend.userId,
    ];
    expect(await names(), [cleo, ben]);

    // Only what the waiting expense needs stays on the device. That is the person's own row.
    await spend(phone, hidden, payer: me, among: {me});
    server.epoch++;
    phone.api.onGroup = (groupId, after, send) => throw offline;
    await phone.engine.run();
    expect((await phone.group(hidden)).members, hasLength(1));
    expect(await names(), [cleo]);
    expect((await phone.friends.watch(cleo).first)!.balances, isNull);

    goOnline(phone);
    await sync(phone);
    expect(await names(), [cleo, ben]);
    expect((await phone.friends.watch(cleo).first)!.balances, isEmpty);
  });

  test('somebody who deleted the account stays until the balance is '
      'zero', () async {
    final hidden = (await withBen()).directGroupId!;
    final me = memberOf(hidden, ana);
    final other = memberOf(hidden, ben);
    await spend(phone, hidden, payer: other, among: {me}, amount: 500);
    await sync(phone);
    server
      ..deleteAccount(ben)
      ..deleteAccount(cleo);
    await sync(phone);

    final [friend] = await all();
    expect((friend.name, friend.userId), (null, ben));
    expect((friend.isAccountDeleted, friend.friendshipId), (true, null));
    expect(friend.balances, [eur(-500)]);
    expect(friend.directGroupId, hidden);

    await pay(phone, hidden, from: me, to: other, amount: 500);
    expect(await all(), isEmpty);
    await expectEqual([phone]);
  });

  test('requests have the newest first', () async {
    for (final email in ['lena@example.com', 'gus@example.com']) {
      await phone.call('request_friend', {'email': email});
    }
    const dan = 'da000000-0000-4000-8000-00000000000a';
    server.profileOf(dan)['display_name'] = 'Dan';
    final dans = SyncDevice(server, dan);
    await sync(dans);
    await dans.call('request_friend', {'email': server.emailOf(ana)});
    await sync(phone);

    final OpenRequests(:incoming, :outgoing) = await phone.friends
        .watchRequests()
        .first;

    expect(
      [for (final request in outgoing) request.email],
      ['gus@example.com', 'lena@example.com'],
    );
    expect((incoming.single.name, incoming.single.userId), ('Dan', dan));
  });

  test('an address is cleaned like on the server', () {
    expect(friendEmailFrom(' Lena@Example.COM\n'), 'lena@example.com');
    for (final wrong in [
      '', 'lena', 'lena@', '@example.com', 'a b@example.com', 'a@b@c', //
      '${'x' * 243}@example.com',
    ]) {
      expect(friendEmailFrom(wrong), isNull, reason: wrong);
    }
  });
}
