import 'package:expense_core/expense_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/sync/online_calls.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/expenses/data/expense_repository.dart';
import 'package:user_app/features/friends/data/friend_actions.dart';
import 'package:user_app/features/friends/data/friend_repository.dart';
import 'package:user_app/features/groups/data/group_actions.dart';
import 'package:user_app/features/groups/data/group_repository.dart';
import 'package:user_app/features/groups/domain/group.dart';
import 'package:user_app/features/settle_up/data/settlement_repository.dart';

import 'support/console.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/memory_databases.dart';
import 'support/sync_device.dart';
import 'support/sync_steps.dart';

/// The balances of groups as the screens get them, from the rows on this device.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSyncServer server;
  late SyncDevice phone;
  late String trip;
  late String anaHere;
  late String benHere;
  late String tom;

  setUp(() async {
    server = serverWithFriends();
    phone = SyncDevice(server, ana);
    await sync(phone);
    trip = await newTrip(phone, friends: {ben});
    tom = await phone.groups.addPlaceholder(trip, 'Tom');
    anaHere = memberOf(trip, ana);
    benHere = memberOf(trip, ben);
  });

  Money eur(int minor) => Money(minor, 'EUR');

  Future<Money?> inList(String groupId) async =>
      (await phone.groups.watchAll().first)
          .singleWhere((entry) => entry.group.id == groupId)
          .balance;

  Future<OverallBalance> overall() async =>
      (await phone.groups.watchOverall().first)!;

  /// Lets the member [creditor] of the trip get back more than `Money` can hold.
  Future<void> spendTooMuch({required String creditor}) async {
    await phone.database.transaction(() async {
      for (var i = 0; i < 9100; i++) {
        await phone.database.customStatement(
          'INSERT INTO settlements (id, group_id, from_member, to_member, '
          'amount_minor, currency, method, settled_on, created_by, created_at) '
          "VALUES ('$i', '$trip', '$creditor', '$tom', $maxEntryMinor, 'EUR', "
          "'cash', '2026-12-21', '$ana', '2026-12-21T10:00:00.000Z')",
        );
      }
    });
  }

  test('expenses, payments and undos count, and the list agrees with the '
      'group', () async {
    await spend(phone, trip, payer: anaHere, among: {anaHere, benHere, tom});
    final gone = await spend(phone, trip, payer: tom, among: {anaHere});
    await phone.expenses.delete(gone);
    await pay(phone, trip, from: benHere, to: anaHere, amount: 400);
    final wrong = await pay(phone, trip, from: tom, to: anaHere, amount: 9);
    await phone.payments.undo(wrong);

    final balances = (await phone.group(trip)).balances!;

    expect(balances.nets, {
      anaHere: eur(1600),
      benHere: eur(-600),
      tom: eur(-1000),
    });
    expect(
      {
        for (final debt in balances.debts)
          debt.debtor: (debt.creditor, debt.amount),
      },
      {benHere: (anaHere, eur(600)), tom: (anaHere, eur(1000))},
    );
    expect(await inList(trip), eur(1600));
  });

  test('all groups together, by currency, with the hidden ones', () async {
    expect(await overall(), OverallBalance(const []));
    await spend(phone, trip, payer: anaHere, among: {benHere}, amount: 1000);
    final hidden = (await phone.friends.watch(cleo).first)!.directGroupId!;
    await spend(
      phone,
      hidden,
      payer: memberOf(hidden, cleo),
      among: {memberOf(hidden, ana)},
      amount: 300,
    );
    final usa = await newTrip(phone);
    await phone.groups.changeCurrencyOfNew(usa, 'USD');
    final joe = await phone.groups.addPlaceholder(usa, 'Joe');
    await spend(
      phone,
      usa,
      payer: joe,
      among: {memberOf(usa, ana)},
      amount: 50,
      currency: 'USD',
    );

    final OverallBalance(:net, :owedToMe, :iOwe, :isPartial) = await overall();

    expect(net, [eur(700), Money(-50, 'USD')]);
    expect(owedToMe, [eur(1000)]);
    expect(iOwe, [eur(300), Money(50, 'USD')]);
    expect(isPartial, isFalse);
  });

  test('the currency of a new group is locked by an amount, until it is '
      'deleted', () async {
    final hasAmounts = throwsA(
      isA<GroupException>().having(
        (e) => e.problem,
        'problem',
        GroupProblem.hasAmounts,
      ),
    );
    final dinner = await spend(phone, trip, payer: anaHere, among: {tom});
    await expectLater(
      phone.groups.changeCurrencyOfNew(trip, 'INR'),
      hasAmounts,
    );
    expect(await phone.groups.changeCurrencyOfNew(trip, 'EUR'), isTrue);

    await phone.expenses.delete(dinner);
    expect(await phone.groups.changeCurrencyOfNew(trip, 'INR'), isTrue);
    await phone.groups.changeCurrencyOfNew(trip, 'EUR');

    await pay(phone, trip, from: tom, to: anaHere);
    await expectLater(
      phone.groups.changeCurrencyOfNew(trip, 'INR'),
      hasAmounts,
    );
  });

  test('amounts beyond the limit take away only the balance of their '
      'group', () async {
    final other = await newTrip(phone, friends: {ben});
    await spend(
      phone,
      other,
      payer: memberOf(other, ana),
      among: {memberOf(other, ben)},
    );
    await spendTooMuch(creditor: anaHere);

    final group = await phone.group(trip);
    expect((group.group.isComplete, group.balances), (true, null));
    expect(group.leaveProblemOf(anaHere), LeaveProblem.noBalance);
    expect(await inList(trip), isNull);
    expect(await inList(other), eur(3000));
    expect((await overall()).net, [eur(3000)]);
    expect((await overall()).isPartial, isTrue);

    final friend = (await phone.friends.watch(ben).first)!;
    expect(friend.balances, [eur(3000)]);
    expect(friend.isPartial, isTrue);
    final part = friend.groups.singleWhere((group) => group.groupId == trip);
    expect((part.isComplete, part.balance), (true, null));
  });

  test('a group whose amounts are beyond the limit has no balance for anybody, '
      'also not for whoever has nothing to do with it', () async {
    await spend(phone, trip, payer: anaHere, among: {anaHere, tom});
    await spendTooMuch(creditor: benHere);

    expect((await phone.group(trip)).balances, isNull);
    expect(await inList(trip), isNull);
    expect(await overall(), OverallBalance(const [null]));
    final friend = (await phone.friends.watch(ben).first)!;
    expect(friend.balances, isEmpty);
    expect(friend.isPartial, isTrue);
  });

  test('large amounts that cancel each other out are fine', () async {
    await spend(phone, trip, payer: anaHere, among: {tom});
    await spendTooMuch(creditor: benHere);
    await phone.database.customStatement(
      'UPDATE settlements SET from_member = to_member, to_member = from_member '
      'WHERE CAST(id AS INTEGER) % 2 = 0',
    );

    expect((await phone.group(trip)).balances!.nets, {
      anaHere: eur(3000),
      benHere: eur(0),
      tom: eur(-3000),
    });
    expect(await inList(trip), eur(3000));
  });

  test('totals leave out a currency that does not fit any more', () {
    const large = 9007199254740991;
    final balance = OverallBalance([
      eur(large),
      eur(500),
      eur(-20),
      Money(7, 'USD'),
      null,
    ]);

    expect(balance.net, [Money(7, 'USD')]);
    expect(balance.owedToMe, [Money(7, 'USD')]);
    expect(balance.iOwe, [eur(20)]);
    expect(balance.isPartial, isTrue);
    expect(OverallBalance([eur(large)]).net, [eur(large)]);
    expect(OverallBalance([eur(large)]).isPartial, isFalse);

    // Only one of the three amounts is too large here.
    final both = OverallBalance([eur(large), eur(500), eur(-500)]);
    expect(both.net, [eur(large)]);
    expect(both.owedToMe, isEmpty);
    expect(both.isPartial, isTrue);
  });

  test('a payment in another currency than the group does not count', () async {
    await sync(phone);
    await phone.call('save_group', {'id': trip, 'default_currency': 'INR'});
    await pay(phone, trip, from: tom, to: anaHere);
    expect((await phone.netsIn(trip))![tom], 1500);

    await consoleOf(() => sync(phone));

    expect((await phone.group(trip)).group.currency, 'INR');
    final payment = (await phone.payments.watchGroup(trip).first).single;
    expect(payment.rejected!.error, 'currency_mismatch');
    expect(payment.counts, isFalse);
    expect((await phone.netsIn(trip))!.values, everyElement(0));
    expect(await inList(trip), Money(0, 'INR'));
  });

  group('what is owed in all groups together', () {
    late SyncDevice laptop;

    setUp(() async {
      await spend(phone, trip, payer: anaHere, among: {tom});
      await sync(phone);
      laptop = SyncDevice(server, ana);
    });

    Future<OverallBalance?> onLaptop() => laptop.groups.watchOverall().first;

    test('is not known before the first sync', () async {
      expect(await onLaptop(), isNull);

      await sync(laptop);

      expect(await onLaptop(), OverallBalance([eur(3000)]));
    });

    test('is not known while a group is missing, also after a new '
        'start', () async {
      laptop.api.onGroup = (groupId, after, send) =>
          groupId == trip ? throw offline : send();
      final seen = <OverallBalance?>[];
      addTearDown(laptop.groups.watchOverall().listen(seen.add).cancel);

      expect(await laptop.engine.run(), SyncProblem.offline);
      expect(await onLaptop(), isNull);

      goOnline(laptop);
      await sync(laptop);
      await pumpEventQueue();
      expect(seen, [
        null,
        OverallBalance([eur(3000)]),
      ]);
    });

    test('says that a group is left out which this app cannot read', () async {
      final other = await newTrip(phone);
      final joe = await phone.groups.addPlaceholder(other, 'Joe');
      await spend(
        phone,
        other,
        payer: joe,
        among: {memberOf(other, ana)},
        amount: 100,
      );
      await sync(phone);
      laptop.api.onGroup = (groupId, after, send) =>
          groupId == trip ? throw const SyncFailure.unknownAnswer() : send();

      await consoleOf(laptop.engine.run);

      expect(await onLaptop(), OverallBalance([eur(-100), null]));
      final friend = (await laptop.friends.watch(ben).first)!;
      expect(friend.balances, isEmpty);
      expect(friend.isPartial, isTrue);

      goOnline(laptop);
      await sync(laptop);
      expect(await onLaptop(), OverallBalance([eur(-100), eur(3000)]));
    });

    test('says it too when only the first part can be read, and not any more '
        'when the group is gone', () async {
      server.pageSize = 1;
      await spend(phone, trip, payer: anaHere, among: {tom});
      await sync(phone);
      laptop.api.onGroup = (groupId, after, send) =>
          groupId == trip && after > 0
          ? throw const SyncFailure.unknownAnswer()
          : send();

      await consoleOf(laptop.engine.run);

      expect((await laptop.group(trip)).group.isComplete, isFalse);
      expect(await onLaptop(), OverallBalance(const [null]));

      await phone.call('delete_group', {'group_id': trip});
      await sync(laptop);
      expect(await onLaptop(), OverallBalance(const []));
    });

    test('keeps the old state of a group that this app cannot read any '
        'more', () async {
      await sync(laptop);
      await spend(phone, trip, payer: anaHere, among: {tom});
      await sync(phone);
      laptop.api.onGroup = (groupId, after, send) =>
          throw const SyncFailure.unknownAnswer();

      await consoleOf(laptop.engine.run);

      expect(await onLaptop(), OverallBalance([eur(3000)]));
    });
  });

  test('every person has their own repositories and actions, and nobody has '
      'none', () async {
    final auth = FakeAuthRepository(const SignedOut());
    final container = ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        databaseStoreProvider.overrideWithValue(MemoryDatabases()),
        server.override,
      ],
    );
    final all = <ProviderListenable<Object?>>[
      groupRepositoryProvider,
      expenseRepositoryProvider,
      settlementRepositoryProvider,
      friendRepositoryProvider,
      onlineCallsProvider,
      groupActionsProvider,
      friendActionsProvider,
    ];
    for (final provider in all) {
      container.listen(provider, (_, _) {});
    }
    await pumpEventQueue();
    expect([for (final p in all) container.read(p)], everyElement(isNull));

    auth.current = const SignedIn(ana, canSync: true);
    await pumpEventQueue();
    final anas = [for (final p in all) container.read(p)];
    expect(anas, everyElement(isNotNull));
    expect(
      await container.read(groupRepositoryProvider)!.watchAll().first,
      isEmpty,
    );
    expect(
      await container.read(friendRepositoryProvider)!.watchAll().first,
      hasLength(2),
    );

    auth.current = const SignedIn(ben, canSync: true);
    await pumpEventQueue();
    for (final (index, provider) in all.indexed) {
      expect(container.read(provider), isNot(same(anas[index])));
      expect(container.read(provider), isNotNull);
    }
  });
}
