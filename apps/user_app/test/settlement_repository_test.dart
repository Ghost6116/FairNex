import 'package:expense_core/expense_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/ids.dart';
import 'package:user_app/features/expenses/domain/day.dart';
import 'package:user_app/features/settle_up/data/settlement_repository.dart';
import 'package:user_app/features/settle_up/domain/payment.dart';
import 'package:user_app/features/settle_up/domain/payment_method.dart';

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
    await sync(phone);
  });

  Matcher failsWith(PaymentProblem problem) => throwsA(
    isA<PaymentException>().having((e) => e.problem, 'problem', problem),
  );

  Future<void> record({
    String? id,
    String? groupId,
    String? from,
    String? to,
    Money? amount,
    String note = '',
    Day? day,
  }) => phone.payments.record(
    id: id ?? SettlementRepository.newId(),
    groupId: groupId ?? trip,
    fromMember: from ?? benHere,
    toMember: to ?? anaHere,
    amount: amount ?? Money(1500, 'EUR'),
    method: PaymentMethod.upi,
    day: day ?? Day(2026, 12, 21),
    note: note,
  );

  Future<List<Payment>> all() => phone.payments.watchGroup(trip).first;

  test('a payment is there at once, and counts', () async {
    final id = SettlementRepository.newId();
    await record(id: id, note: ' For the\ntaxi ');
    // A second tap on "Save".
    await record(id: id, amount: Money(9, 'EUR'));

    final [payment] = await all();
    expect(
      (payment.fromMember, payment.toMember, payment.createdBy),
      (benHere, anaHere, anaHere),
    );
    expect(payment.amount, Money(1500, 'EUR'));
    expect(payment.method, PaymentMethod.upi);
    expect((payment.note, payment.day), ('For the taxi', Day(2026, 12, 21)));
    expect((payment.isWaiting, payment.counts), (true, true));
    expect((payment.canUndo, payment.isUndone), (true, false));
    expect(await phone.netsIn(trip), {anaHere: -1500, benHere: 1500, tom: 0});
    await expectEqual([phone]);
    expect((await all()).single.isWaiting, isFalse);
  });

  test('the newest day comes first', () async {
    for (final (index, day) in [20, 22, 21].indexed) {
      await record(note: '$index', day: Day(2026, 12, day));
    }

    expect([for (final p in await all()) p.note], ['1', '2', '0']);
  });

  test('what the server would refuse is refused by the form', () async {
    for (final wrong in [
      () => record(amount: Money(0, 'EUR')),
      () => record(amount: Money(-1, 'EUR')),
      () => record(amount: Money(maxEntryMinor + 1, 'EUR')),
      () => record(to: benHere),
      () => record(note: 'x' * 201),
    ]) {
      await expectLater(wrong(), throwsArgumentError);
    }
    await expectLater(
      record(amount: Money(1500, 'USD')),
      failsWith(PaymentProblem.anotherCurrency),
    );
    await expectLater(
      record(groupId: SettlementRepository.newId()),
      failsWith(PaymentProblem.gone),
    );
    await expectLater(
      record(from: SettlementRepository.newId()),
      failsWith(PaymentProblem.memberLeft),
    );
    expect(await all(), isEmpty);
    expect(await phone.changes(), isEmpty);
    await record(amount: Money(maxEntryMinor, 'EUR'), note: 'x' * 200);
    await expectEqual([phone]);
  });

  test('an undo is a second row in the other direction, only once', () async {
    final id = await pay(phone, trip, from: benHere, to: anaHere);
    await phone.payments.undo(id);
    await phone.payments.undo(id);

    final list = await all();
    expect(list, hasLength(2));
    final undo = list.singleWhere((payment) => payment.id == undoIdOf(id));
    final payment = list.singleWhere((payment) => payment.id == id);
    expect((undo.fromMember, undo.toMember), (anaHere, benHere));
    expect((undo.reversesId, undo.canUndo), (id, false));
    expect((undo.amount, undo.day), (payment.amount, payment.day));
    expect((payment.isUndone, payment.canUndo), (true, false));
    expect(await phone.netsIn(trip), {anaHere: 0, benHere: 0, tom: 0});

    await expectLater(phone.payments.undo(undo.id), throwsArgumentError);
    await expectLater(
      phone.payments.undo(SettlementRepository.newId()),
      failsWith(PaymentProblem.gone),
    );
    await expectEqual([phone]);
  });

  test('with somebody who has left, a payment can neither be recorded nor '
      'undone', () async {
    final id = await pay(phone, trip, from: tom, to: anaHere);
    await spend(phone, trip, payer: anaHere, among: {tom}, amount: 1500);
    await sync(phone);
    await phone.call('remove_group_member', {'group_id': trip, 'id': tom});
    await sync(phone);

    expect((await all()).single.canUndo, isFalse);
    await expectLater(
      phone.payments.undo(id),
      failsWith(PaymentProblem.memberLeft),
    );
    await expectLater(record(from: tom), failsWith(PaymentProblem.memberLeft));
  });

  test('a rejected payment has no undo', () async {
    final id = await pay(phone, trip, from: tom, to: anaHere);
    await phone.call('remove_group_member', {'group_id': trip, 'id': tom});
    await consoleOf(() => sync(phone));

    expect((await all()).single.canUndo, isFalse);
    await expectLater(
      phone.payments.undo(id),
      failsWith(PaymentProblem.notSaved),
    );
  });
}
