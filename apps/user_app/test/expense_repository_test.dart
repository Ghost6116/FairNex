import 'package:expense_core/expense_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/features/expenses/data/expense_repository.dart';
import 'package:user_app/features/expenses/domain/day.dart';
import 'package:user_app/features/expenses/domain/expense.dart';
import 'package:user_app/features/groups/domain/group_type.dart';

import 'support/console.dart';
import 'support/fake_sync_server.dart';
import 'support/sync_device.dart';
import 'support/sync_steps.dart';

void main() {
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

  ExpenseDraft draft({
    String? id,
    String? groupId,
    String description = 'Dinner',
    Money? total,
    Day? day,
    Map<String, Money>? paid,
    SplitInput? split,
  }) => ExpenseDraft(
    id: id ?? ExpenseRepository.newId(),
    groupId: groupId ?? trip,
    description: description,
    total: total ?? eur(3000),
    day: day ?? Day(2026, 12, 20),
    paid: paid ?? {anaHere: total ?? eur(3000)},
    split: split ?? EqualSplit({anaHere, benHere}),
  );

  Matcher failsWith(ExpenseProblem problem) => throwsA(
    isA<ExpenseException>().having((e) => e.problem, 'problem', problem),
  );

  Future<List<ExpenseEntry>> all() => phone.expenses.watchGroup(trip).first;
  Future<int> waiting() async => (await phone.changes())
      .where((change) => change.kind == OutboxKind.expense)
      .length;

  test('a new expense is there at once, with what the person paid and '
      'owes', () async {
    final id = ExpenseRepository.newId();
    await phone.expenses.save(
      draft(
        id: id,
        description: '  Fish\nand chips ',
        total: eur(1000),
        paid: {anaHere: eur(700), benHere: eur(300), tom: eur(0)},
        split: EqualSplit({anaHere, benHere, tom}),
      ),
    );

    final [entry] = await all();
    expect(entry.description, 'Fish and chips');
    expect(entry.payers, {anaHere: eur(700), benHere: eur(300)});
    final details = (await phone.expenses.watch(id).first)!;
    expect(details.entry, entry);
    final owed = {
      for (final share in details.shares) share.memberId: share.owed,
    };
    expect(owed.values.fold(0, (sum, m) => sum + m.amountMinor), 1000);
    expect(entry.myPart, eur(700) - owed[anaHere]!);
    expect((entry.isWaiting, entry.counts), (true, true));
    expect((details.createdBy, details.updatedBy), (anaHere, anaHere));
  });

  test('without a part in it, there is nothing for the person', () async {
    await spend(phone, trip, payer: benHere, among: {tom});
    await spend(phone, trip, payer: anaHere, among: {anaHere});

    expect({for (final entry in await all()) entry.myPart}, {null, eur(0)});
  });

  test('the newest day comes first, and a page can be asked for', () async {
    for (final (index, day) in [20, 22, 21, 22].indexed) {
      await phone.expenses.save(
        draft(description: '$index', day: Day(2026, 12, day)),
      );
    }
    Future<List<String>> names({int? limit}) async => [
      for (final entry
          in await phone.expenses.watchGroup(trip, limit: limit).first)
        entry.description,
    ];

    expect(await names(), ['3', '1', '2', '0']);
    expect(await names(limit: 2), ['3', '1']);
  });

  test('what the server would refuse is refused by the form', () async {
    final wrong = [
      draft(description: '  '),
      draft(description: 'x' * 201),
      draft(paid: {anaHere: eur(2999)}),
      draft(paid: {}),
      draft(split: EqualSplit(const {})),
      draft(split: PercentSplit({anaHere: 5000, benHere: 4999})),
      draft(total: eur(0), paid: {anaHere: eur(0)}),
      for (final label in ['', 'x' * 101])
        draft(
          split: ItemizedSplit([
            SplitItem(label: label, amount: eur(3000), memberIds: {tom}),
          ]),
        ),
      draft(split: SharesSplit({tom: maxShares + 1})),
      // The rest is a large discount.
      draft(
        split: ItemizedSplit([
          SplitItem(
            label: 'Boat',
            amount: eur(maxEntryMinor + 1),
            memberIds: {tom},
          ),
        ]),
      ),
      draft(
        split: AdjustmentSplit({
          anaHere: eur(maxEntryMinor + 1),
          benHere: eur(-maxEntryMinor - 1),
        }),
      ),
    ];
    for (final (index, draft) in wrong.indexed) {
      await expectLater(
        phone.expenses.save(draft),
        throwsArgumentError,
        reason: '$index',
      );
    }
    await expectLater(
      phone.expenses.save(
        draft(total: Money(3000, 'USD'), paid: {anaHere: Money(3000, 'USD')}),
      ),
      failsWith(ExpenseProblem.anotherCurrency),
    );
    await expectLater(
      phone.expenses.save(draft(groupId: ExpenseRepository.newId())),
      failsWith(ExpenseProblem.groupGone),
    );
    await expectLater(
      phone.expenses.save(draft(paid: {ExpenseRepository.newId(): eur(3000)})),
      failsWith(ExpenseProblem.memberLeft),
    );
    expect(await all(), isEmpty);
    expect(await waiting(), 0);
  });

  test('an expense with too much in it is taken back as a whole', () async {
    final people = {anaHere, benHere, tom};
    for (var i = 4; i <= 100; i++) {
      people.add(await phone.groups.addPlaceholder(trip, 'Person $i'));
    }
    final id = ExpenseRepository.newId();
    await phone.expenses.save(draft(id: id));
    final before = await phone.expenses.watch(id).first;

    await expectLater(
      phone.expenses.save(
        draft(
          id: id,
          split: ItemizedSplit([
            for (var i = 1; i <= 100; i++)
              SplitItem(label: 'Pizza $i', amount: eur(30), memberIds: people),
          ]),
        ),
      ),
      failsWith(ExpenseProblem.tooLarge),
    );

    expect(await phone.expenses.watch(id).first, before);
    // 100 people and 100 items fit when not everybody shares everything.
    await phone.expenses.save(
      draft(
        id: id,
        split: ItemizedSplit([
          for (final (index, person) in people.indexed)
            SplitItem(
              label: 'Pizza $index',
              amount: eur(30),
              memberIds: {person, anaHere},
            ),
        ]),
      ),
    );
    await expectEqual([phone]);
  });

  test('saving the same again sends nothing, and a real change goes '
      'out', () async {
    final id = ExpenseRepository.newId();
    await phone.expenses.save(draft(id: id));
    await sync(phone);
    final before = await phone.expenses.watch(id).first;

    await phone.expenses.save(draft(id: id, description: ' Dinner '));

    expect(await waiting(), 0);
    expect(await phone.expenses.watch(id).first, before);

    await phone.expenses.save(draft(id: id, description: 'Lunch'));
    expect(await waiting(), 1);
    // Back to the old text while the other one can be on its way: it has to go out too.
    await phone.expenses.save(draft(id: id));
    expect(await waiting(), 1);
    await expectEqual([phone]);
  });

  test('an expense stays in its group, and a deleted one stays '
      'deleted', () async {
    final id = ExpenseRepository.newId();
    await phone.expenses.save(draft(id: id));
    final other = await newTrip(phone);
    final me = memberOf(other, ana);
    await expectLater(
      phone.expenses.save(
        draft(
          id: id,
          groupId: other,
          paid: {me: eur(3000)},
          split: EqualSplit({me}),
        ),
      ),
      throwsArgumentError,
    );

    await phone.expenses.delete(id);
    await phone.expenses.delete(id);
    await phone.expenses.delete(ExpenseRepository.newId());

    expect(await all(), isEmpty);
    expect(await phone.expenses.watch(id).first, isNull);
    await expectLater(
      phone.expenses.save(draft(id: id)),
      failsWith(ExpenseProblem.deleted),
    );
  });

  test('after somebody in it has left, only the text and the day '
      'change', () async {
    final id = ExpenseRepository.newId();
    final withTom = draft(
      id: id,
      paid: {tom: eur(3000)},
      split: EqualSplit({tom}),
    );
    await phone.expenses.save(withTom);
    await sync(phone);
    expect((await phone.expenses.watch(id).first)!.areAmountsLocked, isFalse);
    await phone.call('remove_group_member', {'group_id': trip, 'id': tom});
    await sync(phone);

    expect((await phone.expenses.watch(id).first)!.areAmountsLocked, isTrue);
    for (final change in [
      () => phone.expenses.save(draft(id: id)),
      () => phone.expenses.delete(id),
      () => phone.expenses.save(
        draft(paid: {tom: eur(3000)}, split: EqualSplit({tom})),
      ),
    ]) {
      await expectLater(change(), failsWith(ExpenseProblem.memberLeft));
    }
    await phone.expenses.save(
      draft(
        id: id,
        description: 'Breakfast',
        day: Day(2026, 12, 19),
        paid: {tom: eur(3000)},
        split: EqualSplit({tom}),
      ),
    );
    await expectEqual([phone]);
    expect((await all()).single.description, 'Breakfast');
  });

  test('the amounts stay locked while a new text waits', () async {
    final id = ExpenseRepository.newId();
    ExpenseDraft withTom(String description, {int total = 3000}) => draft(
      id: id,
      description: description,
      total: eur(total),
      paid: {tom: eur(total)},
      split: EqualSplit({tom}),
    );
    await phone.expenses.save(withTom('Dinner'));
    await sync(phone);
    await phone.call('remove_group_member', {'group_id': trip, 'id': tom});
    await sync(phone);
    await phone.expenses.save(withTom('Lunch'));

    final waiting = (await phone.expenses.watch(id).first)!;
    expect(waiting.entry.isWaiting, isTrue);
    expect(waiting.areAmountsLocked, isTrue);
    for (final change in [
      () => phone.expenses.save(draft(id: id)),
      () => phone.expenses.save(withTom('Lunch', total: 2000)),
      () => phone.expenses.delete(id),
    ]) {
      await expectLater(change(), failsWith(ExpenseProblem.memberLeft));
    }
    await phone.expenses.save(withTom('Brunch'));
    await expectEqual([phone]);
    expect((await all()).single.description, 'Brunch');
  });

  test('a rejected change and an expense that only this device has are not '
      'locked', () async {
    await sync(phone);
    final fresh = await spend(phone, trip, payer: anaHere, among: {tom});
    await phone.call('remove_group_member', {'group_id': trip, 'id': tom});
    await consoleOf(() => sync(phone));

    final rejected = (await phone.expenses.watch(fresh).first)!;
    expect(rejected.entry.rejected, isNotNull);
    expect(rejected.areAmountsLocked, isFalse);
    await phone.expenses.save(draft(id: fresh));
    await expectEqual([phone]);

    await phone.expenses.delete(fresh);
    expect(await all(), isEmpty);
    await expectEqual([phone]);
  });

  test('the page of a friend shows what is between the two, from all '
      'groups', () async {
    final bens = SyncDevice(server, ben);
    await sync(phone);
    await sync(bens);
    final hidden = (await phone.friends.watch(ben).first)!.directGroupId!;
    final dinner = await spend(
      phone,
      trip,
      payer: anaHere,
      among: {anaHere, benHere, tom},
    );
    final taxi = await spend(
      bens,
      hidden,
      payer: memberOf(hidden, ben),
      among: {memberOf(hidden, ana)},
      amount: 700,
    );
    // Nothing is between the two in these.
    await spend(phone, trip, payer: anaHere, among: {tom});
    await spend(phone, trip, payer: tom, among: {anaHere, benHere});
    await sync(bens);
    await sync(phone);

    final shared = await phone.expenses.watchWith(ben).first;

    expect(
      {for (final entry in shared) entry.expense.id: entry.between},
      {dinner: eur(1000), taxi: eur(-700)},
    );
    expect(await phone.expenses.watchWith(cleo).first, isEmpty);
  });

  test('a list sees every change, and only real ones', () async {
    final seen = <int>[];
    final listening = phone.expenses
        .watchGroup(trip)
        .listen((list) => seen.add(list.length));
    addTearDown(listening.cancel);
    await pumpEventQueue();
    final id = await spend(phone, trip, payer: anaHere, among: {tom});
    await pumpEventQueue();
    await newTrip(phone);
    await pumpEventQueue();
    await phone.expenses.delete(id);
    await pumpEventQueue();

    expect(seen, [0, 1, 0]);
  });

  test('a rejected change says why, and is not waiting any more', () async {
    await sync(phone);
    await spend(phone, trip, payer: anaHere, among: {tom});
    await phone.call('remove_group_member', {'group_id': trip, 'id': tom});
    await consoleOf(() => sync(phone));

    final [entry] = await all();
    expect(entry.isWaiting, isFalse);
    expect(entry.rejected!.kind, OutboxKind.expense);
    expect(entry.rejected!.error, 'member_left');
    expect((await phone.group(trip)).group.type, GroupType.trip);
  });
}
