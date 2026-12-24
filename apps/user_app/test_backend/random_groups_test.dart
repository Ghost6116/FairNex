// Random orders of writes against the real server on this computer. Run it with: bash scripts/test_backend.sh
import 'dart:convert';
import 'dart:math';

import 'package:expense_core/expense_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:uuid/uuid.dart';

import '../test/support/contract/contract_world.dart';
import '../test/support/fake_sync_server.dart';
import 'support/local_backend.dart';
import 'support/real_server.dart';

/// Three friends write whatever they like. The fake server gets the same requests and is the model: it is
/// written from the contract alone. Both have to give the same answers and the same pages, and SQL,
/// expense_core and the model have to agree on every balance.
void main() {
  allowLocalBackendOnly();
  const seed = int.fromEnvironment('SEED', defaultValue: 20261223);
  const steps = int.fromEnvironment('STEPS', defaultValue: 500);

  test('the balances in SQL are those of expense_core', () async {
    final world = _World(Random(seed));
    await world.open();
    try {
      for (var step = 1; step <= steps; step++) {
        await world.doSomething();
        if (step % 100 == 0) await world.compare();
      }
      await world.compare();
    } catch (_) {
      printOnFailure('Seed $seed:\n${world.story.join('\n')}');
      rethrow;
    }
    // Otherwise the test has looked at less than it says.
    expect(world.answers.keys, containsAll(_World.expectedAnswers));
  }, timeout: const Timeout(Duration(minutes: 5)));
}

class _World {
  _World(this._random);

  static const expectedAnswers = {
    'save_expense: ok',
    'save_expense: gone',
    'save_expense: stale',
    'save_expense: member_left',
    'save_expense: currency_mismatch',
    'save_expense: sums_do_not_match',
    'add_settlement: ok',
    'remove_group_member: ok',
    'remove_group_member: member_has_balance',
    'save_group: ok',
    'save_group: currency_locked',
  };

  final Random _random;
  final _real = RealServer();
  final _model = FakeSyncServer();
  final _people = <ContractPerson>[];
  final _groups = <ContractGroup>[];
  final _sent = <(ContractPerson, SyncRequest)>[];

  /// How often each function has given each answer.
  final answers = <String, int>{};
  final story = <String>[];

  T _pick<T>(List<T> list) => list[_random.nextInt(list.length)];
  bool _chance(double chance) => _random.nextDouble() < chance;

  Future<void> open() async {
    final world = ContractWorld()..server = _real;
    for (var i = 0; i < 3; i++) {
      _people.add(await _real.newPerson());
    }
    for (final (one, other) in [(0, 1), (1, 2), (0, 2)]) {
      await world.befriend(_people[one], _people[other]);
      _model.befriend(_people[one].userId, _people[other].userId);
    }
    for (var i = 0; i < 3; i++) {
      await _newGroup();
    }
  }

  /// Sends [request] to both servers.
  Future<void> _send(ContractPerson person, SyncRequest request) async {
    Future<String> answerOf(SyncApi api) async {
      try {
        final answer = await api.save(request);
        return '${answer.result.name} ${answer.rev}';
      } on SyncFailure catch (failure) {
        return failure.code;
      }
    }

    final expected = await answerOf(_model.connect(person.userId));
    final answer = await answerOf(person.api);
    story.add('${request.function} ${jsonEncode(request.payload)}: $answer');
    expect(answer, expected, reason: story.last);
    final key = '${request.function}: ${answer.split(' ').first}';
    answers[key] = (answers[key] ?? 0) + 1;
  }

  Future<void> _call(String function, Json payload) async {
    final person = _pick(_people);
    final request = person.request(
      function,
      payload,
      // An old request that arrives late.
      seq: _chance(0.05) ? 0 : null,
    );
    _sent.add((person, request));
    await _send(person, request);
  }

  Future<void> _newGroup() async {
    final group = ContractGroup(const Uuid().v4());
    _groups.add(group);
    final [owner, ...friends] = [..._people]..shuffle(_random);
    await _send(
      owner,
      owner.request('save_group', {
        'id': group.id,
        'name': 'Trip',
        'type': 'trip',
        'default_currency': _pick(['EUR', 'JPY', 'KWD']),
      }),
    );
    for (final friend in friends) {
      await _send(owner, owner.request('save_group_member', group.add(friend)));
    }
  }

  /// The group as the model has it, with everything in it. Null: nobody is in it any more.
  Json? _contentOf(ContractGroup group) {
    for (final person in _people) {
      final page = _everything(
        (after) => _model.pageOf(person.userId, group.id, after: after),
      );
      if (page != null) return page;
    }
    return null;
  }

  Future<void> doSomething() async {
    if (_chance(0.02)) return _newGroup();
    if (_chance(0.06)) {
      // The answer was lost, and the app sends the request again.
      final (person, request) = _pick(_sent.isEmpty ? [await _first()] : _sent);
      return _send(person, request);
    }
    final group = _pick(_groups);
    final content = _contentOf(group);
    if (content == null) return _newGroup();
    final currency = (content['group']! as Json)['default_currency']! as String;
    final all = content.rows('members');
    final active = [
      for (final row in all)
        if (row['deleted_at'] == null) row,
    ];
    final expenses = content.rows('expenses');
    final payments = content.rows('settlements');
    // Sometimes somebody who left is in it too.
    final people = [
      for (final row in _chance(0.1) ? all : active) row['id']! as String,
    ];

    switch (_random.nextInt(20)) {
      case < 6:
        final id = const Uuid().v4();
        await _call('save_expense', _expense(group, id, people, currency));
      case < 9 when expenses.isNotEmpty:
        final stored = _pick(expenses);
        final id = stored['id']! as String;
        await _call('save_expense', {
          if (_chance(0.3)) ...{
            'id': id,
            'group_id': group.id,
            'description': 'Only the text',
          } else
            ..._expense(group, id, people, currency),
        });
      case 9 when expenses.isNotEmpty:
        await _call('save_expense', {
          'id': _pick(expenses)['id'],
          'group_id': group.id,
          'deleted': true,
        });
      case < 14 when people.length > 1:
        final [from, to, ...] = [...people]..shuffle(_random);
        final debts = simplifiedDebts(_netsOf(content, currency));
        final debt = debts.isEmpty || _chance(0.3) ? null : _pick(debts);
        await _call(
          'add_settlement',
          group.payment(
            from: debt?.debtor ?? from,
            to: debt?.creditor ?? to,
            amount: min(debt?.amount.amountMinor ?? _amount(), maxEntryMinor),
            currency: currency,
          ),
        );
      case 14 when payments.isNotEmpty:
        await _call(
          'add_settlement',
          group.undo(_pick(payments)['id']! as String),
        );
      case 15:
        await _call('save_group_member', {
          'group_id': group.id,
          'id': _chance(0.5) ? const Uuid().v4() : _pick(all)['id'],
          'placeholder_name': 'Tom',
        });
      case 16:
        await _call('save_group_member', group.add(_pick(_people)));
      case 17 || 18:
        final nets = _netsOf(content, currency);
        final settled = [
          for (final row in active)
            if (openBalanceOf(row['id']! as String, nets) == null) row,
        ];
        await _call('remove_group_member', {
          'group_id': group.id,
          'id': _pick(settled.isEmpty || _chance(0.3) ? all : settled)['id'],
        });
      default:
        await _call('save_group', {
          'id': group.id,
          'default_currency': _pick(['EUR', 'JPY', 'KWD']),
        });
    }
  }

  Future<(ContractPerson, SyncRequest)> _first() async {
    final person = _people.first;
    return (person, person.request('save_profile', {'display_name': 'Ana'}));
  }

  int _amount() => switch (_random.nextInt(6)) {
    0 => 1 + _random.nextInt(5),
    1 => maxEntryMinor - _random.nextInt(3),
    _ => 1 + _random.nextInt(50000),
  };

  /// [total] in [count] parts of zero or more.
  List<int> _cut(int total, int count) {
    final cuts = [
      for (var i = 1; i < count; i++)
        (_random.nextDouble() * (total + 1)).floor(),
    ]..sort();
    return [
      for (var i = 0; i < count; i++)
        (i == count - 1 ? total : cuts[i]) - (i == 0 ? 0 : cuts[i - 1]),
    ];
  }

  /// An expense that expense_core has calculated. Now and then something in it is wrong.
  Json _expense(
    ContractGroup group,
    String id,
    List<String> people,
    String currency,
  ) {
    Money money(int minor) => Money(minor, currency);
    while (true) {
      final total = _amount();
      final sharing = ([
        ...people,
      ]..shuffle(_random)).sublist(_random.nextInt(people.length));
      Map<String, T> each<T>(T Function(int index) valueOf) => {
        for (final (index, person) in sharing.indexed) person: valueOf(index),
      };
      final percent = _cut(10000, sharing.length);
      final exact = _cut(total, sharing.length);
      final split = switch (_pick(SplitMethod.values)) {
        SplitMethod.equal => EqualSplit({...sharing}),
        SplitMethod.exact => ExactSplit(each((i) => money(exact[i]))),
        SplitMethod.percent => PercentSplit(each((i) => percent[i])),
        SplitMethod.shares => SharesSplit(each((_) => _random.nextInt(4))),
        SplitMethod.adjustment => AdjustmentSplit(
          each((_) => money(_random.nextInt(20) - 10)),
        ),
        SplitMethod.itemized => ItemizedSplit([
          for (final (index, person) in sharing.indexed)
            SplitItem(
              label: 'Pizza $index',
              amount: money(1 + _random.nextInt(900)),
              memberIds: {person, _pick(sharing)},
            ),
        ]),
      };
      final result = computeSplit(
        expenseId: id,
        total: money(total),
        input: split,
      );
      // Not every random split is one that a form lets through.
      if (result is! ValidSplit) continue;
      final payers = ([...people]..shuffle(_random)).take(2).toList();
      final paid = _cut(total, payers.length);
      final isWrong = _chance(0.05);
      return {
        'id': id,
        'group_id': group.id,
        'description': 'Dinner',
        'total_minor': total,
        'currency': _chance(0.05) ? 'USD' : currency,
        'split_method': split.method.name,
        'expense_date': '2026-12-20',
        'payers': [
          for (final (index, payer) in payers.indexed)
            {
              'member_id': payer,
              'paid_minor': isWrong && index == 0
                  ? (paid[index] - 1).abs()
                  : paid[index],
            },
        ],
        'splits': [
          for (final share in result.shares)
            {
              'member_id': share.memberId,
              'owed_minor': share.owed.amountMinor,
              'weight': share.weight,
            },
        ],
        'items': [
          if (split case ItemizedSplit(:final items))
            for (final item in items)
              {
                'label': item.label,
                'amount_minor': item.amount.amountMinor,
                'member_ids': [...item.memberIds],
              },
        ],
        if (_chance(0.03)) 'deleted': true,
      };
    }
  }

  /// The balances of everybody in [content], added up by expense_core.
  Map<String, Money> _netsOf(Json content, String currency) {
    Map<String, Money> amounts(Object? rows, String key) => {
      for (final row in (rows! as List).cast<Json>())
        row['member_id']! as String: Money(row[key]! as int, currency),
    };
    final nets = netBalances([
      for (final row in content.rows('expenses'))
        if (row['deleted_at'] == null)
          LedgerEntry.expense(
            total: Money(row['total_minor']! as int, currency),
            paid: amounts(row['payers'], 'paid_minor'),
            owed: amounts(row['splits'], 'owed_minor'),
          ),
      for (final row in content.rows('settlements'))
        LedgerEntry.payment(
          fromMember: row['from_member']! as String,
          toMember: row['to_member']! as String,
          amount: Money(row['amount_minor']! as int, currency),
        ),
    ], currency: currency);
    return {
      for (final member in content.rows('members'))
        member['id']! as String: nets[member['id']] ?? Money(0, currency),
    };
  }

  /// Compares every group on both servers, and its balances in all three places.
  Future<void> compare() async {
    final inSql = {
      for (final row in await _real.sql(
        'select g.id, (select jsonb_object_agg(member_id, net_minor) '
        'from private.group_nets(g.id)) as nets from public.groups g '
        "where g.id in (${_groups.map((group) => "'${group.id}'").join(', ')})",
      ))
        row['id']: row['nets'],
    };
    for (final group in _groups) {
      for (final person in _people) {
        final expected = _everything(
          (after) => _model.pageOf(person.userId, group.id, after: after),
        );
        final pages = <int, Json?>{};
        for (int? after = 0; after != null;) {
          final page = await person.page(
            group.id,
            after: after,
            limit: 1 + _random.nextInt(20),
          );
          pages[after] = page;
          after = page?['has_more'] == true
              ? page!['next_after']! as int
              : null;
        }
        final content = _everything((after) => pages[after]);
        expect(_comparable(content), _comparable(expected));
        if (content == null) continue;

        final currency =
            (content['group']! as Json)['default_currency']! as String;
        final nets = {
          for (final MapEntry(key: id, value: net) in _netsOf(
            content,
            currency,
          ).entries)
            id: net.amountMinor,
        };
        expect(inSql[group.id], nets);
        expect(_model.balancesOf(group.id), nets);
      }
    }
  }

  /// All pages of a group in one.
  static Json? _everything(Json? Function(int after) pageAfter) {
    final expenses = <Object?>[];
    final settlements = <Object?>[];
    for (var after = 0; ;) {
      final page = pageAfter(after);
      if (page == null) return null;
      expenses.addAll(page['expenses']! as List);
      settlements.addAll(page['settlements']! as List);
      if (page['has_more'] == false) {
        return {...page, 'expenses': expenses, 'settlements': settlements};
      }
      after = page['next_after']! as int;
    }
  }

  /// [content] in one form for both servers: without the times, of which only it matters whether they are
  /// there.
  static Object? _comparable(Object? content) => switch (jsonDecode(
    jsonEncode(content),
    reviver: (key, value) => switch (key) {
      'created_at' || 'updated_at' || 'deleted_at' => value != null,
      _ => value,
    },
  )) {
    final Json json => {
      ...json,
      for (final key in ['expenses', 'settlements'])
        key: {
          for (final row in (json[key]! as List).cast<Json>()) row['id']: row,
        },
    },
    final other => other,
  };
}

extension on Json {
  List<Json> rows(String key) => (this[key]! as List).cast<Json>();
}
