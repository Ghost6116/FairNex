import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:expense_core/expense_core.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/expense_sync.dart';
import 'package:user_app/core/sync/group_sync.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_runner.dart';
import 'package:user_app/features/expenses/data/expense_repository.dart';
import 'package:user_app/features/expenses/domain/day.dart';
import 'package:user_app/features/expenses/domain/expense.dart';
import 'package:user_app/features/groups/domain/group.dart';
import 'package:user_app/features/groups/domain/group_type.dart';
import 'package:user_app/features/settle_up/data/settlement_repository.dart';
import 'package:user_app/features/settle_up/domain/payment.dart';
import 'package:user_app/features/settle_up/domain/payment_method.dart';

import 'support/fake_sync_server.dart';
import 'support/faulty_network.dart';
import 'support/sync_device.dart';
import 'support/sync_steps.dart';

const _ana = 'a11a0000-0000-4000-8000-000000000001';
const _ben = 'b0b00000-0000-4000-8000-000000000002';
const _cleo = 'c1e00000-0000-4000-8000-000000000009';

/// People use their devices while the network does its worst. Afterwards everybody must agree with the server,
/// and nothing that somebody did last may be lost.
void main() {
  // To look for other orders of events: --dart-define=SEED=1 --dart-define=MORE_ROUNDS=10. A failure names
  // the round.
  const seed = int.fromEnvironment('SEED', defaultValue: 20261223);
  const moreRounds = int.fromEnvironment('MORE_ROUNDS', defaultValue: 1);

  /// Plays many rounds. [devices] says whose device each one is.
  void endUpEqual({
    required List<String> devices,
    required int tabs,
    int rounds = 40,
    int steps = 25,
    bool hasGroups = false,
    bool hasBackup = false,
  }) {
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) {};
    addTearDown(() => debugPrint = debugPrintBefore);

    for (var round = 0; round < rounds * moreRounds; round++) {
      fakeAsync((time) {
        final random = Random(seed + round);
        final world = _World(time, random, devices, tabs, hasGroups: hasGroups);
        try {
          for (var step = 0; step < steps; step++) {
            if (hasBackup && step == steps ~/ 3) world.backUp();
            if (hasBackup && step == steps * 2 ~/ 3) world.restore();
            world.checkWhatWaits(world.doSomething());
          }
          world.calmDown();
          // What was saved after the backup is lost on purpose.
          world.check(hasLastTyped: !hasBackup);
        } catch (_) {
          printOnFailure('Round $round:\n${world.story.join('\n')}');
          rethrow;
        } finally {
          world.end();
        }
      });
    }
  }

  test('one device', () => endUpEqual(devices: [_ana], tabs: 1));
  test('two tabs of one browser', () => endUpEqual(devices: [_ana], tabs: 2));
  test('two devices', () => endUpEqual(devices: [_ana, _ana], tabs: 1));
  test(
    'three devices with two tabs',
    () => endUpEqual(devices: [_ana, _ana, _ana], tabs: 2),
  );
  test(
    'two devices, and the server goes back to a backup',
    () => endUpEqual(devices: [_ana, _ana], tabs: 2, hasBackup: true),
  );

  test(
    'three people with groups',
    () => endUpEqual(
      devices: [_ana, _ben, _cleo],
      tabs: 1,
      rounds: 28,
      steps: 50,
      hasGroups: true,
    ),
  );
  test(
    'four devices with two tabs and groups',
    () => endUpEqual(
      devices: [_ana, _ana, _ben, _cleo],
      tabs: 2,
      rounds: 28,
      steps: 60,
      hasGroups: true,
    ),
  );
  test(
    'three people with groups, and the server goes back to a backup',
    () => endUpEqual(
      devices: [_ana, _ana, _ben, _cleo],
      tabs: 2,
      rounds: 28,
      steps: 60,
      hasGroups: true,
      hasBackup: true,
    ),
  );

  // Not by chance, but at every point of one story. With MORE_ROUNDS above 1, at really every one.
  test('an answer that is lost, and an app that ends, change nothing in the '
      'end', () async {
    final (answerStep, statementStep) = moreRounds > 1 ? (1, 1) : (3, 29);
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) {};
    addTearDown(() => debugPrint = debugPrintBefore);

    final story = _Story();
    final expected = await story.play();
    final requests = story.requests;
    final statements = story.statements;
    expect(requests, greaterThan(50));
    expect(statements, greaterThan(500));

    for (var i = 0; i < requests; i += answerStep) {
      final story = _Story(lostAnswer: i);
      expect(await story.play(), expected, reason: 'answer $i is lost');
      expect(story.hasFailed, isTrue);
    }
    for (var i = 0; i < statements; i += statementStep) {
      final story = _Story(lastStatement: i);
      expect(await story.play(), expected, reason: 'it ends at statement $i');
      expect(story.hasFailed, isTrue);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('the network and the people have done their worst', () {
    expect(FaultyNetwork.faults.keys, {
      'request lost',
      'answer lost',
      'request late',
      'request repeated',
      'server trouble',
    });
    expect(_World.events.keys.toSet(), {
      'group removed with waiting changes',
      'change rejected',
      'group incomplete',
      'nobody removed from a group',
      'expense saved',
      'expense saved in a hidden group',
      'expense edited',
      'expense deleted',
      'payment recorded',
      'payment undone',
      'the last versions compared',
      'refused: member_has_balance',
      'rejected: member_left',
      'rejected: currency_mismatch',
    });
  });
}

typedef _Values = (Object?, Object?, Object?);

class _World {
  _World(
    this._time,
    this._random,
    List<String> people,
    this._tabCount, {
    required this.hasGroups,
  }) {
    if (hasGroups) {
      // So few that a group has more than one page.
      _server
        ..pageSize = 1
        ..befriend(_ana, _ben)
        ..befriend(_ben, _cleo)
        ..befriend(_ana, _cleo);
    }
    for (final person in people) {
      final device = _Device(_server, person, _random);
      _devices.add(device);
      device.openTab();
    }
  }

  /// What has happened in all rounds, to see that they meet the hard cases.
  static final events = <String, int>{};

  final FakeAsync _time;
  final Random _random;
  final int _tabCount;
  final bool hasGroups;
  final _server = FakeSyncServer();
  final _devices = <_Device>[];
  late void Function() _restore;
  var _typed = 0;

  /// Somebody was removed from a group, or a group was deleted. Changes can be lost then.
  var _hasRemoved = false;

  /// The server did not accept something. The person gives it up in the end.
  var _hasRejected = false;

  /// What happened, for the message of a failure.
  final story = <String>[];

  /// Returns the devices on which something can have changed.
  List<_Device> doSomething() {
    final index = _random.nextInt(_devices.length);
    final device = _devices[index];
    switch (_random.nextInt(10)) {
      case < 4:
        if (hasGroups && _random.nextInt(8) > 0) {
          // Some changes in a row, before a sync can run.
          for (var i = 0; i <= _random.nextInt(5); i++) {
            _random.nextInt(3) == 0
                ? _useGroups(device, index)
                : _spend(device, index);
          }
        } else {
          _type(device, index);
        }
      case 4:
        // The system ends the app, perhaps in the middle of a run.
        story.add('device $index restarts');
        device
          ..closeTabs()
          ..openTab();
      case 5 when device.tabs.length < _tabCount:
        story.add('device $index opens a tab');
        device.openTab();
      case 6:
        device.network.isOff = !device.network.isOff;
        story.add('device $index is off: ${device.network.isOff}');
      default:
        final seconds = _random.nextInt(40);
        story.add('$seconds seconds pass');
        _time.elapse(Duration(seconds: seconds));
        return _devices;
    }
    return [device];
  }

  /// Every value is new, so an old one is easy to recognise.
  void _type(_Device device, int index) {
    final number = ++_typed;
    final code = '$number'.padLeft(3, '0');
    final profiles = device.device.profiles;
    // Half of the time it is a form with both fields, which also saves the one that stays as it is.
    final shown = _random.nextBool()
        ? _time.finish(device.device.profile()) as _Values?
        : null;
    final (key, value, save) = switch (_random.nextInt(3)) {
      0 => (
        0,
        'Name $code',
        profiles.save(
          displayName: 'Name $code',
          defaultCurrency: shown?.$2 as String?,
        ),
      ),
      1 => (
        1,
        _currency(number),
        profiles.save(
          displayName: shown?.$1 as String?,
          defaultCurrency: _currency(number),
        ),
      ),
      _ when _random.nextInt(4) == 0 => (2, null, profiles.saveLocale(null)),
      _ => (2, 'de-$code', profiles.saveLocale('de-$code')),
    };
    story.add('device $index types $value');
    device.lastTyped[key] = value;
    _time.finish(save);
  }

  static String _currency(int number) =>
      currencyExponents.keys.elementAt(number % currencyExponents.length);

  T _pick<T>(List<T> list) => list[_random.nextInt(list.length)];

  void _useGroups(_Device device, int index) {
    final groups = device.device.groups;
    final number = '${++_typed}'.padLeft(3, '0');
    final all = _time.finish(groups.watchAll().first);
    void tell(String what) => story.add('device $index: $what');

    if (all.isEmpty || _random.nextInt(6) == 0) {
      final friends = _time.finish(
        device.device.database.select(device.device.database.friends).get(),
      );
      final id = _time.finish(
        groups.create(
          name: 'Trip $number',
          type: GroupType.trip,
          currency: 'EUR',
          friendIds: {
            for (final friend in friends)
              if (_random.nextBool()) friend.userId,
          },
          placeholders: [if (_random.nextBool()) 'Tom $number'],
        ),
      );
      device.lastNames[id] = 'Trip $number';
      tell('creates Trip $number');
      return;
    }

    final Group group = _pick(all).group;
    final details = _time.finish(groups.watch(group.id).first)!;
    final placeholders = [
      for (final member in details.members)
        if (member.isPlaceholder) member,
    ];
    switch (_random.nextInt(10)) {
      case < 2:
        tell('renames ${group.name} to Trip $number');
        device.lastNames[group.id] = 'Trip $number';
        _time.finish(groups.edit(group.id, name: 'Trip $number'));
      case 2:
        tell('switches "simplify" in ${group.name}');
        _time.finish(
          groups.edit(group.id, simplifyDebts: !group.simplifyDebts),
        );
      case 3:
        final currency = _currency(_typed);
        if (!group.isNew) {
          tell('$currency in ${group.name}, online');
          _callServer(device, 'save_group', {
            'id': group.id,
            'default_currency': currency,
          });
          return;
        }
        try {
          final isDone = _time.finish(
            groups.changeCurrencyOfNew(group.id, currency),
          );
          tell('$currency in ${group.name}: $isDone');
        } on GroupException catch (error) {
          expect(error.problem, GroupProblem.hasAmounts);
        }
      case 4:
        final friend = _pick([_ana, _ben, _cleo]);
        tell('adds $friend to ${group.name}');
        try {
          _time.finish(groups.addFriend(group.id, friend));
        } on GroupException catch (error) {
          expect(error.problem, GroupProblem.notAFriend);
        }
      case 5 when placeholders.isNotEmpty:
        final member = _pick(placeholders);
        tell('renames ${member.name} to Mia $number in ${group.name}');
        _time.finish(groups.renamePlaceholder(member.id, 'Mia $number'));
      case 6 || 9 when !group.isNew:
        // The server refuses it for the others. While it is asked, somebody can add an expense for them.
        final settled = [
          for (final member in details.members)
            if (details.balances?.nets[member.id]?.amountMinor == 0) member,
        ];
        final member = _pick(
          settled.isEmpty || _random.nextInt(4) == 0
              ? details.members
              : settled,
        );
        tell('removes ${member.name ?? member.userId} from ${group.name}');
        _callServer(device, 'remove_group_member', {
          'group_id': group.id,
          'id': member.id,
        });
      case 7 when !group.isNew && _random.nextInt(3) == 0:
        tell('deletes ${group.name}');
        _callServer(device, 'delete_group', {'group_id': group.id});
      case 8 when _random.nextBool():
        _changeFriends(device, tell);
      default:
        tell('adds Tom $number to ${group.name}');
        _time.finish(groups.addPlaceholder(group.id, 'Tom $number'));
    }
  }

  /// Adds, changes and deletes expenses and payments, also in the hidden groups.
  void _spend(_Device device, int index) {
    final SyncDevice(:database, :groups, :expenses, :payments) = device.device;
    final ids = [
      for (final row in _time.finish(database.select(database.groups).get()))
        row.id,
    ]..sort();
    if (ids.isEmpty) return;
    final GroupDetails(:group, :members, :balances) = _time.finish(
      groups.watch(_pick(ids)).first,
    )!;
    final active = [
      for (final member in members)
        if (!member.hasLeft) member.id,
    ];
    final number = ++_typed;
    final name = group.name ?? 'a hidden group';
    void tell(String what) => story.add('device $index: $what in $name');

    switch (_random.nextInt(10)) {
      case < 4:
        final id = ExpenseRepository.newId();
        final draft = _draft(id, group, active, number);
        tell('adds $number (${draft.split.method.name}, $id)');
        _time.finish(expenses.save(draft));
        _count('expense saved');
        if (group.name == null) _count('expense saved in a hidden group');
        _remember(device, id);
      case < 7:
        final list = _time.finish(expenses.watchGroup(group.id).first);
        if (list.isEmpty) return;
        final id = _pick(list).id;
        try {
          if (_random.nextInt(3) == 0) {
            tell('deletes $id');
            _time.finish(expenses.delete(id));
            _count('expense deleted');
          } else {
            tell('changes $id to $number');
            _time.finish(expenses.save(_draft(id, group, active, number)));
            _count('expense edited');
          }
          _remember(device, id);
        } on ExpenseException catch (error) {
          // A rejected deletion is still in the list.
          expect(
            error.problem,
            isIn([ExpenseProblem.memberLeft, ExpenseProblem.deleted]),
          );
        }
      case < 9 when active.length > 1:
        final debts = [
          for (final debt in balances?.debts ?? const <Debt>[])
            if (active.contains(debt.debtor) && active.contains(debt.creditor))
              debt,
        ];
        final pair = [...active]..shuffle(_random);
        // Mostly somebody pays back what they owe. Then people can leave.
        final (from, to, amount) = debts.isEmpty || _random.nextInt(4) == 0
            ? (pair[0], pair[1], Money(number, group.currency))
            : switch (_pick(debts)) {
                Debt(:final debtor, :final creditor, :final amount) => (
                  debtor,
                  creditor,
                  amount,
                ),
              };
        tell('pays $amount from $from to $to');
        _time.finish(
          payments.record(
            id: SettlementRepository.newId(),
            groupId: group.id,
            fromMember: from,
            toMember: to,
            amount: amount,
            method: _pick(PaymentMethod.values),
            day: Day(2026, 12, 21),
          ),
        );
        _count('payment recorded');
      default:
        final List<Payment> list = [
          for (final payment in _time.finish(
            payments.watchGroup(group.id).first,
          ))
            if (payment.canUndo) payment,
        ];
        if (list.isEmpty) return;
        final payment = _pick(list);
        tell('undoes ${payment.id}');
        _time.finish(payments.undo(payment.id));
        _count('payment undone');
    }
  }

  ExpenseDraft _draft(String id, Group group, List<String> active, int number) {
    Money money(int minor) => Money(minor, group.currency);
    final people = ([
      ...active,
    ]..shuffle(_random)).take(1 + _random.nextInt(active.length));
    final total = 1 + _random.nextInt(9999);
    final first = _random.nextInt(total + 1);
    return ExpenseDraft(
      id: id,
      groupId: group.id,
      description: 'Dinner $number',
      total: money(total),
      day: Day(2026, 12, 1 + _random.nextInt(20)),
      paid: active.length > 1 && _random.nextBool()
          ? {active[0]: money(first), active[1]: money(total - first)}
          : {_pick(active): money(total)},
      split: switch (_random.nextInt(6)) {
        0 => EqualSplit({...people}),
        1 => SharesSplit({
          for (final person in people) person: 1 + _random.nextInt(3),
        }),
        2 => ExactSplit({
          for (final person in people)
            person: money(person == people.first ? total : 0),
        }),
        3 => PercentSplit({
          for (final (index, person) in people.indexed)
            person: index == 0 ? 10000 - (people.length - 1) * 33 : 33,
        }),
        // Nobody has to pay less than nothing, however small the total is.
        4 => AdjustmentSplit({
          for (final person in people)
            person: money(
              person == people.first ? total ~/ 2 : -(total ~/ 1000),
            ),
        }),
        _ => ItemizedSplit([
          for (final (index, person) in people.indexed)
            SplitItem(
              label: 'Pizza $index',
              amount: money(10 + index),
              memberIds: {person, people.first},
            ),
        ]),
      },
    );
  }

  /// What the person sees of an expense after they have changed it.
  void _remember(_Device device, String expenseId) =>
      device.lastExpenses[expenseId] = _contentOf(device, expenseId);

  String _contentOf(_Device device, String expenseId) => jsonEncode(
    _time.finish(ExpenseSync(device.device.database).contentOf(expenseId)),
  );

  /// Two friends part, or become friends again. Whoever is no friend cannot be added any more.
  void _changeFriends(_Device device, void Function(String what) tell) {
    final user = device.device.userId;
    final other = _pick([_ana, _ben, _cleo]..remove(user));
    final friends = _time.finish(_server.connect(user).overview()).friends;
    for (final friend in friends) {
      if (friend['user_id'] != other) continue;
      tell('is no friend of $other any more');
      return _callServer(device, 'remove_friend', {'id': friend['id']});
    }
    tell('is a friend of $other again');
    _server.befriend(user, other);
  }

  /// A button that works only with a connection.
  void _callServer(_Device device, String function, Map<String, Object?> p) {
    if (device.network.isOff) return;
    if (function case 'remove_group_member' || 'delete_group') {
      _hasRemoved = true;
    }
    try {
      _time.finish(device.device.call(function, p));
    } on SyncFailure catch (failure) {
      story.add('refused: ${failure.code}');
      if (failure.code == 'member_has_balance') {
        _count('refused: member_has_balance');
      }
    }
  }

  /// The network works again, and everybody opens the app once more.
  void calmDown() {
    for (final device in _devices) {
      device.network
        ..isOff = false
        ..isHealed = true;
    }
    // Until the last request from before has arrived.
    _time.elapse(const Duration(minutes: 10));
    // People try again what was refused, and then give it up. What it has held back can be refused after that.
    for (var giveUp = false; ; giveUp = true) {
      _syncAll();
      final hasRejected = [
        for (final device in _devices)
          for (final change in device.tabs.last.status.rejected)
            (device.tabs.last, change),
      ];
      if (hasRejected.isEmpty) break;
      for (final (tab, change) in hasRejected) {
        _hasRejected = true;
        _count('change rejected');
        if (change.error case 'member_left' || 'currency_mismatch') {
          _count('rejected: ${change.error}');
        }
        _time.finish(giveUp ? tab.discard(change) : tab.retry(change));
      }
    }
    _syncAll();
    _syncAll();
  }

  void _syncAll() {
    for (final device in _devices) {
      _time.finish(device.tabs.last.syncNow());
    }
  }

  void backUp() {
    story.add('the server makes a backup');
    _restore = _server.backup();
  }

  void restore() {
    story.add('the server goes back to the backup');
    _restore();
  }

  /// What a person has typed stays on the screen until the server has it.
  void checkWhatWaits(List<_Device> devices) {
    for (final device in devices) {
      final database = device.device.database;
      final groups = {
        for (final group in _time.finish(
          database.select(database.groups).get(),
        ))
          group.id: group,
      };
      if (groups.values.any((group) => !group.isComplete)) {
        _count('group incomplete');
      }
      for (final change in _time.finish(device.device.changes())) {
        final Map<String, Object?> shown;
        switch (change.kind) {
          case OutboxKind.profile:
            final (name, currency, locale) =
                _time.finish(device.device.profile())! as _Values;
            shown = {
              'display_name': name,
              'default_currency': currency,
              'locale': locale,
            };
          case OutboxKind.group:
            shown = GroupSync.fieldsOf(groups[change.rowId]!);
          case OutboxKind.member:
            expect(groups, contains(change.groupId));
            final member = _time.finish(
              (database.select(
                database.groupMembers,
              )..where((row) => row.id.equals(change.rowId))).getSingle(),
            );
            expect(member.hasLeft, isFalse);
            shown = const {};
          case OutboxKind.expense:
            expect(
              _contentOf(device, change.rowId),
              device.lastExpenses[change.rowId],
            );
            shown = const {};
          case OutboxKind.payment:
            expect(
              _time.finish(
                (database.select(
                  database.settlements,
                )..where((row) => row.id.equals(change.rowId))).get(),
              ),
              hasLength(1),
            );
            shown = const {};
        }
        final waiting = change.fields;
        expect({for (final key in waiting.keys) key: shown[key]}, waiting);
      }
    }
  }

  void check({required bool hasLastTyped}) {
    for (final person in {for (final d in _devices) d.device.userId}) {
      final saved = savedProfile(_server, person);
      final groups = _time.finish(groupsAtServer(_server, person));
      story.add('the server has $saved and $groups for $person');
      final devices = [
        for (final device in _devices)
          if (device.device.userId == person) device,
      ];
      for (final device in devices) {
        expect(_time.finish(device.device.changes()), isEmpty);
        // Nobody has asked for a profile that is still empty.
        expect(_time.finish(device.device.profile()), saved);
        expect(_time.finish(device.device.groupsHere()), groups);
        expect(device.tabs.last.status.waiting, 0);
        final database = device.device.database;
        for (final lost in _time.finish(
          database.select(database.lostChanges).get(),
        )) {
          _count('group removed with waiting changes');
          expect(lost.changes, isPositive);
        }
      }
      if (hasLastTyped) _checkLastTyped(devices, saved! as _Values);
    }
    if (hasLastTyped && hasGroups && !_hasRemoved) {
      _count('nobody removed from a group');
      _checkLastNames();
      if (!_hasRejected) _checkLastExpenses();
    }
  }

  void _checkLastTyped(List<_Device> devices, _Values saved) {
    final (name, currency, locale) = saved;
    for (final (key, value) in [name, currency, locale].indexed) {
      final lastTyped = {
        for (final device in devices)
          if (device.lastTyped.containsKey(key)) device.lastTyped[key],
      };
      expect(value, lastTyped.isEmpty ? isNull : isIn(lastTyped));
    }
  }

  /// The name of a group is the last one that was typed on one of the devices.
  void _checkLastNames() {
    for (final device in _devices) {
      final groups = _time.finish(device.device.groups.watchAll().first);
      for (final GroupListEntry(:group) in groups) {
        expect(
          group.name,
          isIn([for (final d in _devices) d.lastNames[group.id]]),
        );
      }
      for (final id in device.lastNames.keys) {
        expect(groups.map((entry) => entry.group.id), contains(id));
      }
    }
  }

  /// Every expense is the way one of the devices has left it, and what one of them has deleted is gone.
  void _checkLastExpenses() {
    final last = <String, Set<String>>{};
    for (final device in _devices) {
      for (final MapEntry(key: id, value: content)
          in device.lastExpenses.entries) {
        (last[id] ??= {}).add(content);
      }
    }
    for (final device in _devices) {
      final database = device.device.database;
      for (final row in _time.finish(
        database.select(database.expenses).get(),
      )) {
        expect(row.isDeleted, last[row.id]!.any(_isDeletion));
        // A deleted one keeps the content that the server had before.
        if (!row.isDeleted) {
          expect(last[row.id], contains(_contentOf(device, row.id)));
        }
        _count('the last versions compared');
      }
    }
  }

  static bool _isDeletion(String content) => content.contains('"deleted":true');

  void end() {
    for (final device in _devices) {
      device.closeTabs();
    }
    _time.flushMicrotasks();
  }

  static void _count(String event) => events[event] = (events[event] ?? 0) + 1;
}

class _Device {
  _Device(FakeSyncServer server, String userId, this._random)
    : device = SyncDevice(server, userId);

  final Random _random;
  final SyncDevice device;
  late final network = FaultyNetwork(device.connection, _random);
  final tabs = <SyncRunner>[];

  /// The last value that was typed here, by the place of the field in the profile.
  final lastTyped = <int, String?>{};

  /// The last name that was typed here for a group, by its id.
  final lastNames = <String, String>{};

  /// What an expense looked like after it was last changed here, by its id.
  final lastExpenses = <String, String>{};

  void openTab() => tabs.add(
    SyncRunner(
      database: device.database,
      api: network,
      ownerId: device.userId,
      random: _random,
    ),
  );

  void closeTabs() {
    for (final tab in tabs) {
      tab.dispose();
    }
    tabs.clear();
  }
}

/// Three people with two devices each. Ben is removed while his devices hold changes, the server goes back to a
/// backup, and he is added again. One thing goes wrong on the way, and the app starts again at once.
class _Story extends QueryInterceptor {
  _Story({this.lostAnswer, this.lastStatement});

  /// The number of the request whose answer never arrives.
  final int? lostAnswer;

  /// The number of the statement in the local databases at which the app ends. The database takes back what the
  /// open transaction has done.
  final int? lastStatement;

  final _server = serverWithFriends()..pageSize = 1;

  /// How many there were in the syncs of the story so far.
  var requests = 0;
  var statements = 0;
  var hasFailed = false;
  var _isCounting = false;

  /// Returns what everybody sees at the end.
  Future<List<Object?>> play() async {
    final [anas, anasSecond, bens, bensSecond, cleos, cleosSecond] = [
      for (final person in [ana, ana, ben, ben, cleo, cleo])
        _StoryDevice(_server, person, this),
    ];
    final all = [anas, anasSecond, bens, bensSecond, cleos, cleosSecond];
    for (final device in all) {
      await sync(device);
    }

    final trip = await newTrip(anas, friends: {ben});
    final tom = await anas.groups.addPlaceholder(trip, 'Tom');
    final anaIn = memberOf(trip, ana);
    final benIn = memberOf(trip, ben);
    final cleoIn = memberOf(trip, cleo);
    for (final device in [anas, bens, bensSecond]) {
      await _sync(device);
    }

    // The amounts can always be divided: who gets a leftover cent depends on the random id.
    final restore = _server.backup();
    await spend(bens, trip, payer: anaIn, among: {anaIn, tom}, amount: 120);
    await _sync(bens);
    final payment = await pay(
      bensSecond,
      trip,
      from: tom,
      to: anaIn,
      amount: 48,
    );
    await _sync(bensSecond);
    await _sync(anas);
    await anas.call('remove_group_member', {'group_id': trip, 'id': benIn});
    await spend(bensSecond, trip, payer: anaIn, among: {tom}, amount: 72);
    await anas.payments.undo(payment);
    await _sync(bens);

    restore();
    await _sync(anas);
    await anas.groups.addFriend(trip, ben);
    await anas.groups.addFriend(trip, cleo);
    await spend(anas, trip, payer: benIn, among: {cleoIn, benIn}, amount: 40);
    for (final device in [anas, bensSecond, bens, anasSecond, cleos]) {
      await _sync(device);
    }

    await expectEqual(all);
    final seen = <Object?>[];
    for (final device in all) {
      final group = await device.group(trip);
      seen.add({
        for (final member in group.members)
          member.name: group.balances!.nets[member.id]!.amountMinor,
      });
      await device.database.close();
    }
    return seen;
  }

  Future<void> _sync(SyncDevice device) async {
    final hadFailed = hasFailed;
    _isCounting = true;
    try {
      await device.engine.run();
    } on Object {
      if (hadFailed || !hasFailed) rethrow;
    } finally {
      _isCounting = false;
    }
    if (hasFailed && !hadFailed) await sync(device);
  }

  Future<T> _request<T>(Future<T> Function() send) async {
    final isLost = _isCounting && requests++ == lostAnswer;
    final answer = await send();
    if (!isLost) return answer;
    hasFailed = true;
    throw offline;
  }

  Future<T> _statement<T>(Future<T> Function() run) {
    if (_isCounting && statements++ == lastStatement) {
      hasFailed = true;
      throw StateError('The app ends');
    }
    return run();
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _statement(() => super.runSelect(executor, statement, args));

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _statement(() => super.runInsert(executor, statement, args));

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _statement(() => super.runUpdate(executor, statement, args));

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _statement(() => super.runDelete(executor, statement, args));

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) => _statement(() => super.runBatched(executor, statements));

  @override
  Future<void> commitTransaction(TransactionExecutor inner) =>
      _statement(() => super.commitTransaction(inner));
}

class _StoryDevice extends SyncDevice {
  _StoryDevice(super.server, super.userId, this._story) {
    api
      ..onOverview = _story._request
      ..onGroup = ((groupId, after, send) => _story._request(send))
      ..onSave = (request, send) => _story._request(send);
  }

  final _Story _story;

  @override
  AppDatabase get database => _database;
  late final _database = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory().interceptWith(_story),
      closeStreamsSynchronously: true,
    ),
  );
}
