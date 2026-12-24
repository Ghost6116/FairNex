import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:expense_core/expense_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/ids.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/expenses/data/expense_repository.dart';
import 'package:user_app/features/expenses/domain/day.dart';
import 'package:user_app/features/expenses/domain/expense.dart';
import 'package:user_app/features/friends/domain/friend.dart';
import 'package:user_app/features/groups/domain/group.dart';
import 'package:user_app/features/settle_up/domain/payment.dart';

import 'support/console.dart';
import 'support/fake_sync_server.dart';
import 'support/sync_device.dart';
import 'support/sync_steps.dart';

/// Expenses, payments and friends between devices. Together with group_sync_test.dart, every row of the table
/// "What happens when" in docs/SYNC_CONTRACT.md has a test here that names it.
void main() {
  late FakeSyncServer server;
  late SyncDevice phone;
  late SyncDevice laptop;
  late SyncDevice bens;
  late SyncDevice cleos;

  /// A trip of Ana, Ben and Tom, who has no account. All three devices have it.
  late String trip;
  late String anaHere;
  late String benHere;
  late String tom;

  setUp(() async {
    server = serverWithFriends();
    phone = SyncDevice(server, ana);
    laptop = SyncDevice(server, ana);
    bens = SyncDevice(server, ben);
    cleos = SyncDevice(server, cleo);
    await sync(phone);
    trip = await newTrip(phone, friends: {ben});
    tom = await phone.groups.addPlaceholder(trip, 'Tom');
    anaHere = memberOf(trip, ana);
    benHere = memberOf(trip, ben);
    await expectEqual([phone, laptop, bens]);
    server.requests.clear();
  });

  /// The server does not accept something in this run.
  Future<void> syncWithRefusal(SyncDevice device) =>
      consoleOf(() => sync(device));

  Future<List<ExpenseEntry>> expensesOn(SyncDevice device) =>
      device.expenses.watchGroup(trip).first;

  Future<List<Payment>> paymentsOn(SyncDevice device) =>
      device.payments.watchGroup(trip).first;

  /// The next request of [device] is lost on its way. Returns it, so that it can arrive later.
  Future<SyncRequest> loseRequest(SyncDevice device) async {
    late SyncRequest lost;
    device.api.onSave = (request, send) {
      lost = request;
      throw offline;
    };
    expect(await device.engine.run(), SyncProblem.offline);
    device.api.onSave = null;
    return lost;
  }

  /// The next request of [device] arrives, but its answer is lost.
  Future<void> loseAnswer(SyncDevice device) async {
    device.api.onSave = (request, send) async {
      await send();
      throw offline;
    };
    expect(await device.engine.run(), SyncProblem.offline);
    device.api.onSave = null;
  }

  Future<void> removeTom() async =>
      phone.call('remove_group_member', {'group_id': trip, 'id': tom});

  group('expenses', () {
    test('a group is created offline with members and expenses: sent in the '
        'order of the contract', () async {
      goOffline(phone);
      final porto = await newTrip(phone, friends: {ben});
      final me = memberOf(porto, ana);
      final other = memberOf(porto, ben);
      final dinner = await spend(phone, porto, payer: me, among: {me, other});
      final payment = await pay(phone, porto, from: other, to: me);
      await phone.payments.undo(payment);
      // It works at once.
      expect(await phone.netsIn(porto), {me: 1500, other: -1500});
      goOnline(phone);

      await expectEqual([phone, laptop, bens]);

      expect(
        [
          for (final request in server.requests)
            (request.function, request.payload['id']),
        ],
        [
          ('save_group', porto),
          ('save_group_member', other),
          ('save_expense', dinner),
          ('add_settlement', payment),
          ('add_settlement', undoIdOf(payment)),
        ],
      );
      expect(server.requests[2].payload, {
        'id': dinner,
        'group_id': porto,
        'description': 'Dinner',
        'total_minor': 3000,
        'currency': 'EUR',
        'split_method': 'equal',
        'expense_date': '2026-12-20',
        'payers': [
          {'member_id': me, 'paid_minor': 3000},
        ],
        'splits': [
          for (final id in [me, other]..sort())
            {'member_id': id, 'owed_minor': 1500, 'weight': null},
        ],
        'items': <Object?>[],
      });
      expect(server.requests[3].payload, {
        'id': payment,
        'group_id': porto,
        'from_member': other,
        'to_member': me,
        'amount_minor': 1500,
        'currency': 'EUR',
        'method': 'cash',
        'note': null,
        'settled_on': '2026-12-21',
      });
      expect(server.requests[4].payload, {
        'id': undoIdOf(payment),
        'group_id': porto,
        'reverses_id': payment,
      });
      expect(await bens.netsIn(porto), {me: 1500, other: -1500});
    });

    test('if the group is rejected, no expense and no payment of it is '
        'sent', () async {
      final porto = await newTrip(phone);
      final me = memberOf(porto, ana);
      final mia = await phone.groups.addPlaceholder(porto, 'Mia');
      final dinner = await spend(phone, porto, payer: me, among: {me, mia});
      final payment = await pay(phone, porto, from: mia, to: me);
      await phone.payments.undo(payment);
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT422', 'invalid_payload');
      await syncWithRefusal(phone);
      await syncWithRefusal(phone);
      phone.api.onSave = null;

      expect(server.requests, isEmpty);
      final [rejected, ...waiting] = await phone.changes();
      expect(rejected.rowId, porto);
      expect(waiting.map((change) => change.state).toSet(), {
        OutboxState.waiting,
      });

      expect(await phone.engine.countDependent(OutboxKind.group, porto), 4);
      await phone.engine.discard(OutboxKind.group, porto);

      expect(await phone.changes(), isEmpty);
      expect(await phone.database.expensePayers.count().getSingle(), 0);
      expect(dinner, isNotEmpty);
      await expectEqual([phone, bens]);
    });

    test('all split methods come back as they were typed', () async {
      const label = 'Pizza ';
      final total = Money(1001, 'EUR');
      final splits = [
        EqualSplit({anaHere, benHere, tom}),
        ExactSplit({anaHere: Money(1000, 'EUR'), tom: Money(1, 'EUR')}),
        PercentSplit({anaHere: 3333, benHere: 6667, tom: 0}),
        SharesSplit({anaHere: 2, tom: 1}),
        AdjustmentSplit({anaHere: Money(-100, 'EUR'), tom: Money(50, 'EUR')}),
        ItemizedSplit([
          SplitItem(
            label: label,
            amount: Money(700, 'EUR'),
            memberIds: {tom, anaHere},
          ),
          SplitItem(
            label: 'Wine',
            amount: Money(200, 'EUR'),
            memberIds: {benHere},
          ),
        ]),
      ];
      final ids = [for (final _ in splits) ExpenseRepository.newId()];
      for (final (i, split) in splits.indexed) {
        await phone.expenses.save(
          ExpenseDraft(
            id: ids[i],
            groupId: trip,
            description: 'Dinner $i',
            total: total,
            day: Day(2026, 12, 20 + i),
            paid: {anaHere: Money(1, 'EUR'), benHere: Money(1000, 'EUR')},
            split: split,
          ),
        );
      }

      await expectEqual([phone, bens, laptop]);

      for (final (i, split) in splits.indexed) {
        final there = (await bens.expenses.watch(ids[i]).first)!;
        expect(there.split.runtimeType, split.runtimeType);
        expect(there.split.memberIds, split.memberIds);
        switch (there.split) {
          case EqualSplit():
            break;
          case ExactSplit(:final amounts):
            expect(amounts, (split as ExactSplit).amounts);
          case PercentSplit(:final basisPoints):
            expect(basisPoints, (split as PercentSplit).basisPoints);
          case SharesSplit(:final shares):
            expect(shares, (split as SharesSplit).shares);
          case AdjustmentSplit(:final adjustments):
            expect(adjustments, (split as AdjustmentSplit).adjustments);
          case ItemizedSplit(:final items):
            expect(
              [for (final i in items) (i.label, i.amount.amountMinor)],
              [('Pizza', 700), ('Wine', 200)],
            );
            expect(items.first.memberIds, {anaHere, tom});
        }
        expect(there.createdBy, anaHere);
        expect(there.entry.isWaiting, isFalse);
      }
    });

    test('an expense arrives for somebody who was removed: "Try again" works '
        'after the person was added again', () async {
      final dinner = await spend(
        bens,
        trip,
        payer: benHere,
        among: {benHere, tom},
      );
      await removeTom();
      await syncWithRefusal(bens);

      final [entry] = await expensesOn(bens);
      expect(entry.rejected!.error, 'member_left');
      expect((entry.counts, entry.isWaiting), (true, false));
      expect((await bens.netsIn(trip))![benHere], 1500);

      await sync(phone);
      await phone.groups.renamePlaceholder(tom, 'Tom');
      await sync(phone);
      await bens.engine.retry(OutboxKind.expense, dinner);
      await expectEqual([bens, phone]);
      expect((await phone.netsIn(trip))![tom], -1500);
    });

    test('an expense arrives with a member that the group never had: the app '
        'avoids it by waiting', () async {
      final mia = await phone.groups.addPlaceholder(trip, 'Mia');
      await spend(phone, trip, payer: anaHere, among: {anaHere, mia});
      await spend(phone, trip, payer: mia, among: {anaHere}, amount: 200);
      phone.api.onSave = (request, send) =>
          request.function == 'save_group_member'
          ? throw SyncFailure.ofServer('PT409', 'group_full')
          : send();
      await syncWithRefusal(phone);

      expect(server.requests, isEmpty);
      expect(
        [for (final entry in await expensesOn(phone)) entry.isWaiting],
        [true, true],
      );

      phone.api.onSave = null;
      await phone.engine.retry(OutboxKind.member, mia);
      await expectEqual([phone, bens]);
      expect((await bens.netsIn(trip))![mia], -1300);

      // Only a changed app does this.
      final content = server.requests.last.payload;
      await expectLater(
        phone.call('save_expense', {
          ...content,
          'id': ExpenseRepository.newId(),
          'payers': [
            {'member_id': ExpenseRepository.newId(), 'paid_minor': 3000},
          ],
        }),
        throwsA(
          isA<SyncFailure>().having((f) => f.code, 'code', 'member_not_found'),
        ),
      );
    });

    test('"Discard" for a member who is not there takes the expense and the '
        'payment along', () async {
      final kept = await spend(phone, trip, payer: anaHere, among: {tom});
      await expectEqual([phone, bens]);
      final mia = await phone.groups.addPlaceholder(trip, 'Mia');
      await spend(phone, trip, payer: anaHere, among: {mia}, id: kept);
      await pay(phone, trip, from: mia, to: anaHere);
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT409', 'group_full');
      await syncWithRefusal(phone);
      phone.api.onSave = null;

      expect(await phone.engine.countDependent(OutboxKind.member, mia), 2);
      await phone.engine.discard(OutboxKind.member, mia);

      // The first version of the expense has to come back before anything is added up.
      expect((await phone.group(trip)).balances, isNull);
      expect((await phone.groups.watchAll().first).single.balance, isNull);
      expect(await phone.groups.watchOverall().first, isNull);
      await expectEqual([phone, bens]);
      expect((await phone.netsIn(trip))![tom], -3000);
    });

    test('two people edit the same expense offline: the second one to arrive '
        'replaces the first completely', () async {
      final dinner = await spend(
        phone,
        trip,
        payer: anaHere,
        among: {anaHere, benHere},
      );
      await expectEqual([phone, laptop, bens]);
      await spend(
        phone,
        trip,
        id: dinner,
        payer: anaHere,
        among: {anaHere, benHere, tom},
        amount: 9000,
        description: 'Dinner with Tom',
      );
      await spend(
        bens,
        trip,
        id: dinner,
        payer: benHere,
        among: {anaHere, benHere},
        amount: 4000,
      );
      await sync(phone);
      await sync(bens);

      await expectEqual([phone, laptop, bens]);

      for (final device in [phone, laptop, bens]) {
        expect(await device.netsIn(trip), {
          anaHere: -2000,
          benHere: 2000,
          tom: 0,
        });
        final [entry] = await expensesOn(device);
        expect((entry.description, entry.total.amountMinor), ('Dinner', 4000));
      }
    });

    test('the version of somebody else stays out while a change '
        'waits', () async {
      final dinner = await spend(
        phone,
        trip,
        payer: anaHere,
        among: {anaHere, benHere},
      );
      await expectEqual([phone, bens]);
      await spend(phone, trip, id: dinner, payer: anaHere, among: {benHere});
      server.writesToday[ana] = 2000;
      await spend(bens, trip, id: dinner, payer: benHere, among: {anaHere});
      await sync(bens);

      expect(await phone.engine.run(), SyncProblem.later);
      expect((await phone.netsIn(trip))![anaHere], 3000);

      server.writesToday[ana] = 0;
      await expectEqual([phone, bens]);
      expect((await bens.netsIn(trip))![anaHere], 3000);
    });

    test('somebody edits an expense that was deleted: it stays '
        'deleted', () async {
      final dinner = await spend(
        phone,
        trip,
        payer: anaHere,
        among: {anaHere, benHere},
      );
      await expectEqual([phone, laptop, bens]);
      await phone.expenses.delete(dinner);
      await spend(bens, trip, id: dinner, payer: benHere, among: {anaHere});
      expect((await bens.netsIn(trip))![benHere], 3000);
      await sync(phone);

      bens.api.onGroup = (groupId, after, send) => throw offline;
      expect(await bens.engine.run(), SyncProblem.offline);
      // The answer alone is enough.
      expect(await expensesOn(bens), isEmpty);
      expect((await bens.netsIn(trip))![benHere], 0);

      goOnline(bens);
      await expectEqual([phone, laptop, bens]);
      expect(await bens.expenses.watch(dinner).first, isNull);
    });

    test('two phones delete the same expense', () async {
      final dinner = await spend(
        phone,
        trip,
        payer: anaHere,
        among: {anaHere, benHere},
      );
      await expectEqual([phone, bens]);
      server.requests.clear();
      await phone.expenses.delete(dinner);
      await bens.expenses.delete(dinner);

      await expectEqual([phone, bens, laptop]);

      expect(server.requests, hasLength(2));
      expect(server.requests.first.payload['deleted'], isTrue);
      expect(await expensesOn(laptop), isEmpty);
      expect((await laptop.netsIn(trip))![anaHere], 0);
    });

    for (final isForgotten in [false, true]) {
      test('created and deleted offline, and the first save arrives '
          'late${isForgotten ? ', after 90 days' : ''}', () async {
        final dinner = await spend(
          phone,
          trip,
          payer: anaHere,
          among: {benHere},
        );
        final late = await loseRequest(phone);
        await phone.expenses.delete(dinner);
        await sync(phone);
        if (isForgotten) server.forgetRequestsOf(ana);

        final answer = await phone.connection.save(late);

        expect(answer.result, isForgotten ? SyncResult.gone : SyncResult.stale);
        await expectEqual([phone, bens]);
        expect((await bens.netsIn(trip))![anaHere], 0);
      });
    }

    test('an expense is repeated after 90 days: it replaces what is '
        'there', () async {
      final dinner = await spend(phone, trip, payer: anaHere, among: {benHere});
      await loseAnswer(phone);
      server.forgetRequestsOf(ana);
      await sync(bens);
      await spend(bens, trip, id: dinner, payer: benHere, among: {anaHere});
      await sync(bens);

      await expectEqual([phone, bens]);

      expect((await bens.netsIn(trip))![anaHere], 3000);
    });

    test('an expense is repeated after 90 days, and somebody has deleted '
        'it', () async {
      final dinner = await spend(phone, trip, payer: anaHere, among: {benHere});
      await loseAnswer(phone);
      server.forgetRequestsOf(ana);
      await sync(bens);
      await bens.expenses.delete(dinner);
      await sync(bens);

      await expectEqual([phone, bens]);

      expect(await expensesOn(phone), isEmpty);
    });

    test('the currency changes while somebody\'s expense waits: it does not '
        'count, and saving it again works', () async {
      final dinner = await spend(
        bens,
        trip,
        payer: benHere,
        among: {anaHere, benHere},
      );
      await phone.call('save_group', {'id': trip, 'default_currency': 'INR'});
      await syncWithRefusal(bens);

      final [entry] = await expensesOn(bens);
      expect(entry.rejected!.error, 'currency_mismatch');
      expect((entry.counts, entry.myPart), (false, Money(1500, 'EUR')));
      final group = await bens.group(trip);
      expect(group.group.currency, 'INR');
      expect(group.balances!.nets[benHere], Money(0, 'INR'));
      expect(group.balances!.debts, isEmpty);
      expect(
        (await bens.groups.watchAll().first).single.balance,
        Money(0, 'INR'),
      );

      await spend(
        bens,
        trip,
        id: dinner,
        payer: benHere,
        among: {anaHere, benHere},
        amount: 270000,
        currency: 'INR',
      );
      await expectEqual([bens, phone]);
      expect((await phone.netsIn(trip))![anaHere], -135000);
    });

    test('a late change of the currency goes out before the expense that needs '
        'it', () async {
      final porto = await newTrip(phone);
      await loseAnswer(phone);
      expect(await phone.groups.changeCurrencyOfNew(porto, 'INR'), isTrue);
      // The device hears that the server has the group, while the new currency waits.
      server.writesToday[ana] = 2000;
      expect(await phone.engine.run(), SyncProblem.later);
      server.writesToday[ana] = 0;
      final me = memberOf(porto, ana);
      await spend(phone, porto, payer: me, among: {me}, currency: 'INR');
      // Another copy of this device was there first.
      final state = await phone.database.syncState.all().getSingle();
      await phone.connection.save(
        SyncRequest(
          function: 'save_group',
          opId: ExpenseRepository.newId(),
          deviceId: state.deviceId,
          seq: 1000,
          payload: {'id': porto},
        ),
      );

      await expectEqual([phone, laptop]);

      expect((await laptop.group(porto)).group.currency, 'INR');
    });

    test('a deletion is refused, because somebody in the expense has left: it '
        'does not count until "Discard" brings it back', () async {
      final dinner = await spend(
        phone,
        trip,
        payer: anaHere,
        among: {anaHere, benHere},
      );
      final toms = await spend(phone, trip, payer: tom, among: {tom});
      await expectEqual([phone, bens]);
      await bens.expenses.delete(toms);
      await removeTom();
      await syncWithRefusal(bens);

      final list = await expensesOn(bens);
      expect({for (final entry in list) entry.id}, {dinner, toms});
      final entry = list.singleWhere((entry) => entry.id == toms);
      expect(entry.rejected!.error, 'member_left');
      expect((entry.isDeleted, entry.counts), (true, false));

      await bens.engine.discard(OutboxKind.expense, toms);
      await expectEqual([bens, phone]);
      final back = (await expensesOn(bens))
          .singleWhere((entry) => entry.id == toms);
      expect((back.isDeleted, back.counts), (false, true));
    });

    test('an answer in a wrong form changes nothing', () async {
      final dinner = await spend(phone, trip, payer: anaHere, among: {benHere});
      await sync(phone);
      void Function(Json row) spoil = (row) {};
      bens.api.onGroup = (groupId, after, send) async {
        final page = (await send())!;
        page.expenses.forEach(spoil);
        return page;
      };
      for (final wrong in <void Function(Json row)>[
        (row) => row['total_minor'] = '3000',
        (row) => row['expense_date'] = '2026-02-30',
        (row) => row['split_method'] = 'by_mood',
        (row) => row['payers'] = [3000],
        (row) => row['splits'] = null,
        (row) => row['items'] = [
          {
            'position': 1,
            'label': 'Pizza',
            'amount_minor': 1,
            'member_ids': [7],
          },
        ],
      ]) {
        spoil = wrong;
        final console = await consoleOf(
          () async => expect(await bens.engine.run(), SyncProblem.later),
        );
        expect(console, contains('[unknown_answer]'));
        expect(await expensesOn(bens), isEmpty);
      }
      goOnline(bens);
      await expectEqual([bens]);
      expect((await expensesOn(bens)).single.id, dinner);
    });
  });

  group('payments', () {
    test('a payment is repeated after 90 days: never a second '
        'payment', () async {
      final payment = await pay(phone, trip, from: benHere, to: anaHere);
      await loseAnswer(phone);
      server.forgetRequestsOf(ana);

      await expectEqual([phone, bens]);

      expect((await paymentsOn(bens)).single.id, payment);
      expect((await bens.netsIn(trip))![benHere], 1500);
    });

    test('two phones undo the same payment: one row, the one of the '
        'first', () async {
      final payment = await pay(phone, trip, from: benHere, to: anaHere);
      await expectEqual([phone, bens, laptop]);
      await phone.payments.undo(payment);
      await bens.payments.undo(payment);
      await sync(bens);

      await expectEqual([phone, laptop, bens]);

      for (final device in [phone, laptop, bens]) {
        final [undo, first] = await paymentsOn(device);
        expect((undo.id, undo.reversesId), (undoIdOf(payment), payment));
        expect(undo.createdBy, benHere);
        expect((first.isUndone, first.canUndo), (true, false));
        expect((await device.netsIn(trip))![benHere], 0);
      }
    });

    test('two people record the same payment, each on their own phone: the '
        'list shows both, and one of them is undone', () async {
      await spend(phone, trip, payer: anaHere, among: {anaHere, benHere});
      await pay(phone, trip, from: benHere, to: anaHere);
      final second = await pay(bens, trip, from: benHere, to: anaHere);

      await expectEqual([bens, phone, laptop]);
      expect(await paymentsOn(laptop), hasLength(2));
      expect((await laptop.netsIn(trip))![benHere], 1500);

      await phone.payments.undo(second);
      await expectEqual([phone, bens, laptop]);
      expect((await laptop.netsIn(trip))![benHere], 0);
    });

    test('an undo arrives before its payment: nothing is stored, and later it '
        'works', () async {
      final payment = await pay(phone, trip, from: benHere, to: anaHere);
      final undo = {
        'id': undoIdOf(payment),
        'group_id': trip,
        'reverses_id': payment,
      };
      await expectLater(
        laptop.call('add_settlement', undo),
        throwsA(
          isA<SyncFailure>().having((f) => f.code, 'code', 'payment_not_found'),
        ),
      );

      await sync(phone);
      expect((await laptop.call('add_settlement', undo)).result, SyncResult.ok);
      await expectEqual([phone, laptop, bens]);
      expect((await phone.netsIn(trip))![benHere], 0);
    });

    test('the undo of a rejected payment waits, and "Discard" takes it '
        'along', () async {
      final payment = await pay(phone, trip, from: tom, to: anaHere);
      await phone.payments.undo(payment);
      await laptop.call('remove_group_member', {'group_id': trip, 'id': tom});
      server.requests.clear();
      await syncWithRefusal(phone);

      expect(server.requests.single.payload['id'], payment);
      final [undo, first] = await paymentsOn(phone);
      expect((undo.isWaiting, first.rejected?.error), (true, 'member_left'));
      expect((await phone.netsIn(trip))![tom], 0);

      expect(await phone.engine.countDependent(OutboxKind.payment, payment), 1);
      await phone.engine.discard(OutboxKind.payment, payment);
      expect(await paymentsOn(phone), isEmpty);
      await expectEqual([phone, bens]);
    });
  });

  group('leaving', () {
    test('an offline rename arrives for a placeholder who was removed from a '
        'full group: group_full', () async {
      await expectEqual([bens]);
      await bens.groups.renamePlaceholder(tom, 'Tommy');
      await removeTom();
      await sync(phone);
      for (var i = 2; i < 100; i++) {
        await phone.groups.addPlaceholder(trip, 'Person $i');
      }
      await sync(phone);

      await syncWithRefusal(bens);

      final group = (await bens.group(trip)).group;
      expect(group.rejected.single.error, 'group_full');
      await bens.engine.discard(OutboxKind.member, tom);
      await expectEqual([bens, phone]);
    });

    test('a friend is added who has 400 groups already: the member stays here, '
        'and "Try again" works when there is room', () async {
      final hers = [for (var i = 1; i <= 400; i++) ExpenseRepository.newId()];
      for (final id in hers) {
        await cleos.call('save_group', {
          'id': id,
          'name': 'Trip',
          'type': 'trip',
          'default_currency': 'EUR',
        });
      }
      final cleoHere = await phone.groups.addFriend(trip, cleo);

      await syncWithRefusal(phone);

      final group = await phone.group(trip);
      expect(group.group.rejected.single.error, 'too_many_groups');
      expect(
        group.members.singleWhere((m) => m.id == cleoHere).rejected!.error,
        'too_many_groups',
      );

      await cleos.call('delete_group', {'group_id': hers.first});
      await phone.engine.retry(OutboxKind.member, cleoHere);
      await expectEqual([phone, bens]);
      expect((await bens.group(trip)).members, hasLength(4));
    });

    test('the last real person leaves: the group is deleted, also when '
        'placeholders owe each other something', () async {
      final mia = await phone.groups.addPlaceholder(trip, 'Mia');
      await spend(phone, trip, payer: tom, among: {mia});
      await expectEqual([phone, bens]);
      await bens.call('remove_group_member', {'group_id': trip, 'id': benHere});
      await expectEqual([bens, phone]);

      await phone.call('remove_group_member', {
        'group_id': trip,
        'id': anaHere,
      });

      await expectEqual([phone, laptop, bens]);
      for (final device in [phone, laptop, bens]) {
        expect(await device.groups.watch(trip).first, isNull);
        expect(await device.database.expenses.count().getSingle(), 0);
        expect(await device.database.expenseSplits.count().getSingle(), 0);
      }
    });

    test('two people leave at the same moment: the second one is the '
        'last', () async {
      final answers = await Future.wait([
        phone.call('remove_group_member', {'group_id': trip, 'id': anaHere}),
        bens.call('remove_group_member', {'group_id': trip, 'id': benHere}),
      ]);

      expect(answers.map((answer) => answer.result), [
        SyncResult.ok,
        SyncResult.ok,
      ]);
      await expectEqual([phone, laptop, bens]);
      expect(await phone.groups.watch(trip).first, isNull);
      expect(await bens.groups.watch(trip).first, isNull);
    });

    test('an expense and a leave arrive at the same moment, the expense '
        'first: member_has_balance', () async {
      await spend(phone, trip, payer: anaHere, among: {benHere});
      await sync(phone);

      await expectLater(
        bens.call('remove_group_member', {'group_id': trip, 'id': benHere}),
        throwsA(
          isA<SyncFailure>().having(
            (f) => f.code,
            'code',
            'member_has_balance',
          ),
        ),
      );

      await expectEqual([bens, phone]);
      expect((await bens.netsIn(trip))![benHere], -3000);
    });

    test('an expense and a leave arrive at the same moment, the leave first: '
        'member_left', () async {
      final dinner = await spend(phone, trip, payer: anaHere, among: {benHere});
      await bens.call('remove_group_member', {'group_id': trip, 'id': benHere});

      await syncWithRefusal(phone);

      expect((await expensesOn(phone)).single.rejected!.error, 'member_left');
      // The way out besides "Discard": without the person who left.
      await spend(phone, trip, id: dinner, payer: anaHere, among: {tom});
      await expectEqual([phone, laptop, bens]);
      expect((await laptop.netsIn(trip))![tom], -3000);
    });

    test('leaving or deleting a group is repeated with a new operation id: '
        'not_a_member, and the next run removes the group', () async {
      Future<void> twice(SyncDevice device, String function, Json p) async {
        expect((await device.call(function, p)).result, SyncResult.ok);
        await expectLater(
          device.call(function, p),
          throwsA(
            isA<SyncFailure>().having((f) => f.code, 'code', 'not_a_member'),
          ),
        );
        await expectEqual([device]);
        expect(await device.groups.watch(trip).first, isNull);
      }

      await twice(bens, 'remove_group_member', {
        'group_id': trip,
        'id': benHere,
      });
      await twice(phone, 'delete_group', {'group_id': trip});
    });

    test('somebody leaves and comes back: the device gets all '
        'expenses again', () async {
      await spend(phone, trip, payer: anaHere, among: {tom});
      await expectEqual([phone, bens]);
      await bens.call('remove_group_member', {'group_id': trip, 'id': benHere});
      await sync(bens);
      await sync(phone);
      await phone.groups.addFriend(trip, ben);
      await sync(phone);

      await expectEqual([bens, phone]);

      expect((await bens.netsIn(trip))![tom], -3000);
    });
  });

  for (final isRestored in [false, true]) {
    test('an app that was offline for months has changes for a group that is '
        'deleted for good${isRestored ? ', and the epoch is new' : ''}: the '
        'group does not come back', () async {
      await bens.groups.edit(trip, name: 'Porto');
      await spend(bens, trip, payer: benHere, among: {anaHere});
      await phone.call('delete_group', {'group_id': trip});
      server
        ..cleanUp()
        ..forgetRequestsOf(ben);
      if (isRestored) server.epoch++;

      await consoleOf(() => sync(bens));

      expect(await bens.groups.watchLost().first, [
        LostGroup(groupId: trip, name: 'Porto', changes: 2),
      ]);
      await expectEqual([bens, phone]);
    });
  }

  group('friends', () {
    const dan = 'da000000-0000-4000-8000-00000000000a';
    late SyncDevice dans;

    setUp(() async {
      server.profileOf(dan)['display_name'] = 'Dan';
      dans = SyncDevice(server, dan);
      await sync(dans);
    });

    Future<void> ask(SyncDevice device, String email) async => expect(
      (await device.call('request_friend', {'email': email})).result,
      SyncResult.ok,
    );

    Future<SyncResult> answer(
      SyncDevice device,
      String id, {
      required bool accept,
    }) async => (await device.call('answer_friend_request', {
      'id': id,
      'accept': accept,
    })).result;

    Future<OpenRequests> requestsOn(SyncDevice device) async {
      await sync(device);
      return device.friends.watchRequests().first;
    }

    Future<List<String?>> friendsOn(SyncDevice device) async {
      await sync(device);
      return [
        for (final friend in await device.friends.watchAll().first) friend.name,
      ];
    }

    test(
      'two people ask each other: the first "Accept" makes them friends, and '
      'the other request stays open until it is withdrawn',
      () async {
        await ask(phone, server.emailOf(dan));
        await ask(dans, server.emailOf(ana));
        final toDan = (await requestsOn(dans)).incoming.single;
        final toAna = (await requestsOn(phone)).incoming.single;
        expect((toDan.name, toAna.name), ('Ana', 'Dan'));

        expect(await answer(phone, toAna.id, accept: true), SyncResult.ok);
        expect(await answer(dans, toDan.id, accept: true), SyncResult.gone);

        expect(await friendsOn(phone), ['Ben', 'Cleo', 'Dan']);
        expect(await friendsOn(dans), ['Ana']);
        expect((await requestsOn(dans)).incoming, isEmpty);
        final OpenRequests(:incoming, :outgoing) = await requestsOn(phone);
        expect(incoming, isEmpty);
        expect(outgoing.single.id, toDan.id);

        await phone.call('remove_friend', {'id': toDan.id});
        expect((await requestsOn(phone)).outgoing, isEmpty);
        expect(await friendsOn(phone), ['Ben', 'Cleo', 'Dan']);
        await expectEqual([phone, dans]);
      },
    );

    test('a request goes to an address without an account: whoever signs up '
        'with it sees it', () async {
      await ask(phone, 'lena@example.com');
      expect(
        (await requestsOn(phone)).outgoing.single.email,
        'lena@example.com',
      );
      const lena = 'fe000000-0000-4000-8000-00000000000c';
      server.setEmail(lena, 'lena@example.com');

      final incoming = (await requestsOn(SyncDevice(server, lena))).incoming;

      expect(incoming.single.userId, ana);
    });

    test('a request goes to somebody who is a friend already: it stays open, '
        'and the friend does not see it', () async {
      await ask(phone, server.emailOf(ben));

      expect((await requestsOn(phone)).outgoing, hasLength(1));
      expect((await requestsOn(bens)).incoming, isEmpty);
    });

    test('a declined person asks again: the other one does not see '
        'it', () async {
      await ask(dans, server.emailOf(ana));
      final request = (await requestsOn(phone)).incoming.single;
      expect(await answer(phone, request.id, accept: false), SyncResult.ok);
      expect((await requestsOn(phone)).incoming, isEmpty);
      expect((await requestsOn(dans)).outgoing, hasLength(1));

      await dans.call('remove_friend', {'id': request.id});
      await ask(dans, server.emailOf(ana));

      expect((await requestsOn(dans)).outgoing, hasLength(1));
      expect((await requestsOn(phone)).incoming, isEmpty);
    });

    test('a request is withdrawn while the other one accepts: the first one '
        'counts', () async {
      await ask(phone, server.emailOf(dan));
      final first = (await requestsOn(dans)).incoming.single.id;
      await phone.call('remove_friend', {'id': first});
      expect(await answer(dans, first, accept: true), SyncResult.gone);
      expect(await friendsOn(dans), isEmpty);

      await ask(phone, server.emailOf(dan));
      final second = (await requestsOn(dans)).incoming.single.id;
      expect(await answer(dans, second, accept: true), SyncResult.ok);
      // "Withdraw" ends the new friendship.
      await phone.call('remove_friend', {'id': second});

      expect(await friendsOn(dans), isEmpty);
      expect(await friendsOn(phone), ['Ben', 'Cleo']);
      await expectEqual([phone, dans]);
    });

    test('a friend is removed and has an expense for two waiting: like a '
        'deleted group', () async {
      final friend = (await bens.friends.watch(ana).first)!;
      final hidden = friend.directGroupId!;
      final here = (memberOf(hidden, ben), memberOf(hidden, ana));
      await spend(bens, hidden, payer: here.$1, among: {here.$1, here.$2});
      await pay(bens, hidden, from: here.$2, to: here.$1);
      await phone.call('remove_friend', {'id': friend.friendshipId});

      await syncWithRefusal(bens);

      expect(await bens.groups.watchLost().first, [
        LostGroup(groupId: hidden, name: 'Ana', changes: 2),
      ]);
      expect(await friendsOn(bens), ['Cleo']);
      await expectEqual([bens, phone]);
    });

    test('friends part and find each other again: the hidden group comes back '
        'with everything', () async {
      final friend = (await bens.friends.watch(ana).first)!;
      final hidden = friend.directGroupId!;
      final me = memberOf(hidden, ben);
      final other = memberOf(hidden, ana);
      await spend(bens, hidden, payer: me, among: {me, other});
      await pay(bens, hidden, from: other, to: me);
      await expectEqual([bens, phone]);
      await phone.call('remove_friend', {'id': friend.friendshipId});
      await expectEqual([bens, phone]);
      expect(await bens.groups.watch(hidden).first, isNull);

      server.befriend(ben, ana);

      await expectEqual([bens, phone]);
      expect(await bens.expenses.watchGroup(hidden).first, hasLength(1));
      expect(await bens.payments.watchGroup(hidden).first, hasLength(1));
    });
  });

  group('a backup is restored (new epoch)', () {
    test('an expense that is not in the backup is sent like a new one, with '
        'the people in it', () async {
      final restore = server.backup();
      final mia = await phone.groups.addPlaceholder(trip, 'Mia');
      final dinner = await spend(phone, trip, payer: anaHere, among: {mia});
      final lunch = await spend(phone, trip, payer: anaHere, among: {tom});
      await expectEqual([phone, bens, laptop]);
      await spend(
        phone,
        trip,
        id: dinner,
        payer: anaHere,
        among: {mia},
        amount: 500,
      );
      restore();
      server.requests.clear();

      await expectEqual([phone, bens, laptop]);

      expect(
        [for (final request in server.requests) request.payload['id']],
        [mia, dinner],
      );
      expect((await bens.netsIn(trip))![mia], -500);
      // Nobody has changed this one since. It is lost like everything after the backup.
      expect(await bens.expenses.watch(lunch).first, isNull);
    });

    test('the undo of a payment that is not in the backup takes the payment '
        'along', () async {
      final restore = server.backup();
      final payment = await pay(phone, trip, from: benHere, to: anaHere);
      await expectEqual([phone, bens]);
      await phone.payments.undo(payment);
      restore();
      server.requests.clear();

      await expectEqual([phone, bens, laptop]);

      expect(
        [for (final request in server.requests) request.payload['id']],
        [payment, undoIdOf(payment)],
      );
      expect((await bens.netsIn(trip))![benHere], 0);
      expect(await paymentsOn(bens), hasLength(2));
    });

    test('a payment that is still there is not sent again', () async {
      final payment = await pay(bens, trip, from: benHere, to: anaHere);
      await expectEqual([bens, phone]);
      final restore = server.backup();
      await phone.payments.undo(payment);
      restore();
      server.requests.clear();

      await expectEqual([phone, bens]);

      expect(server.requests.single.payload['id'], undoIdOf(payment));
    });

    test('a hidden group cannot be sent: it goes with its expense, and the app '
        'says how many', () async {
      const dan = 'da000000-0000-4000-8000-00000000000a';
      server.profileOf(dan)['display_name'] = 'Dan';
      final restore = server.backup();
      server.befriend(ana, dan);
      await sync(phone);
      final hidden = (await phone.friends.watch(dan).first)!.directGroupId!;
      final me = memberOf(hidden, ana);
      await spend(phone, hidden, payer: me, among: {memberOf(hidden, dan)});
      restore();

      await expectEqual([phone]);

      expect(await phone.groups.watchLost().first, [
        LostGroup(groupId: hidden, name: 'Dan', changes: 1),
      ]);
      expect(await phone.friends.watch(dan).first, isNull);
    });
  });

  test('the data of a browser was copied to another computer: an expense gets '
      'through with a new device id', () async {
    final dinner = await spend(phone, trip, payer: anaHere, among: {benHere});
    await expectEqual([phone, bens]);
    final state = await phone.database.syncState.all().getSingle();
    await laptop.connection.save(
      SyncRequest(
        function: 'save_expense',
        opId: ExpenseRepository.newId(),
        deviceId: state.deviceId,
        seq: 50000000,
        payload: {'id': dinner, 'group_id': trip, 'description': 'Copy'},
      ),
    );
    await phone.expenses.delete(dinner);

    await expectEqual([phone, laptop, bens]);

    expect(await expensesOn(bens), isEmpty);
    final after = await phone.database.syncState.all().getSingle();
    expect(after.deviceId, isNot(state.deviceId));
  });

  test('many expenses and payments come in pages, and nothing is added up before the last '
      'one', () async {
    server.pageSize = 7;
    for (var i = 1; i <= 30; i++) {
      await spend(phone, trip, payer: anaHere, among: {tom}, amount: i);
      if (i.isEven) await pay(phone, trip, from: tom, to: anaHere, amount: i);
    }
    await sync(phone);
    final seen = <Money?>[];
    bens.api.onGroup = (groupId, after, send) async {
      seen.add((await bens.group(trip)).balances?.nets[tom]);
      return send();
    };

    await expectEqual([bens]);

    expect(seen.first, Money(0, 'EUR'));
    expect(seen.length, greaterThan(5));
    expect(seen.skip(1), everyElement(isNull));
    expect((await bens.netsIn(trip))![tom], -225);
  });

  test('nothing in a group outlives it', () async {
    await phone.expenses.save(
      ExpenseDraft(
        id: ExpenseRepository.newId(),
        groupId: trip,
        description: 'Dinner',
        total: Money(100, 'EUR'),
        day: Day(2026, 12, 20),
        paid: {anaHere: Money(100, 'EUR')},
        split: ItemizedSplit([
          SplitItem(
            label: 'Pizza',
            amount: Money(100, 'EUR'),
            memberIds: {anaHere},
          ),
        ]),
      ),
    );
    await pay(phone, trip, from: tom, to: anaHere);
    await expectEqual([phone, bens]);
    await phone.call('delete_group', {'group_id': trip});

    await sync(bens);

    final AppDatabase(
      :expenses,
      :expensePayers,
      :expenseSplits,
      :expenseItems,
      :expenseItemMembers,
      :settlements,
    ) = bens.database;
    for (final count in [
      expenses.count(),
      expensePayers.count(),
      expenseSplits.count(),
      expenseItems.count(),
      expenseItemMembers.count(),
      settlements.count(),
    ]) {
      expect(await count.getSingle(), 0);
    }
  });
}
