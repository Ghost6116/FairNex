import 'dart:math';

import 'package:expense_core/expense_core.dart';
import 'package:test/test.dart';

/// An expense whose total is the sum of what was [paid].
LedgerEntry _expense(
  Map<String, int> paid,
  Map<String, int> owed, {
  String currency = 'EUR',
}) => LedgerEntry.expense(
  total: Money(paid.values.fold(0, (a, b) => a + b), currency),
  paid: _money(paid, currency),
  owed: _money(owed, currency),
);

Map<String, Money> _money(
  Map<String, int> amounts, [
  String currency = 'EUR',
]) =>
    amounts.map((member, amount) => MapEntry(member, Money(amount, currency)));

LedgerEntry _payment(String from, String to, int amountMinor) =>
    LedgerEntry.payment(
      fromMember: from,
      toMember: to,
      amount: Money(amountMinor, 'EUR'),
    );

Debt _debt(String debtor, String creditor, int amountMinor) =>
    Debt(debtor: debtor, creditor: creditor, amount: Money(amountMinor, 'EUR'));

List<Debt> _pairwise(Iterable<LedgerEntry> entries) =>
    pairwiseDebts(entries, currency: 'EUR');

List<Debt> _simplified(Iterable<LedgerEntry> entries) =>
    simplifiedDebts(netBalances(entries, currency: 'EUR'));

/// The trip of docs/DESIGN.md, section 8.
final _lisbon = [
  for (final (payer, total) in [
    ('ansh', 9600), // dinner
    ('ansh', 1280), // tram
    ('ansh', 13960), // boat tour
    ('jonas', 1560), // pastries
  ])
    _expense(
      {payer: total},
      {
        for (final member in ['ansh', 'jonas', 'lena', 'priya'])
          member: total ~/ 4,
      },
    ),
];

/// A made-up group with several payers, uneven shares and payments.
List<LedgerEntry> _randomEntries(Random random, List<String> members) {
  Map<String, int> parts(int total) {
    final result = <String, int>{};
    var left = total;
    while (left > 0) {
      final part = 1 + random.nextInt(left);
      final member = members[random.nextInt(members.length)];
      result[member] = (result[member] ?? 0) + part;
      left -= part;
    }
    return result;
  }

  return [
    for (var n = random.nextInt(12); n > 0; n--)
      if (random.nextInt(4) == 0)
        _payment(
          members.first,
          members[1 + random.nextInt(members.length - 1)],
          1 + random.nextInt(100000),
        )
      else
        () {
          // Small totals too, because rounding shows there.
          final total = 1 + random.nextInt(random.nextBool() ? 20 : 1000000);
          return _expense(parts(total), parts(total));
        }(),
  ];
}

List<String> _randomMembers(Random random) => [
  for (var n = 2 + random.nextInt(7); n > 0; n--) 'member $n',
];

/// Checks that [debts] settle exactly [nets], and that each one makes sense.
void _expectSettles(List<Debt> debts, Map<String, Money> nets, String reason) {
  final left = {
    for (final MapEntry(key: member, value: net) in nets.entries)
      member: net.amountMinor,
  };
  final pairs = <String>{};
  for (final Debt(:debtor, :creditor, :amount) in debts) {
    expect(amount.amountMinor, greaterThan(0), reason: reason);
    expect(debtor, isNot(creditor), reason: reason);
    final pair = ([debtor, creditor]..sort()).join(' and ');
    expect(pairs.add(pair), isTrue, reason: '$reason: $pair twice');
    left[debtor] = left[debtor]! + amount.amountMinor;
    left[creditor] = left[creditor]! - amount.amountMinor;
  }
  expect(left.values, everyElement(0), reason: reason);
  final order = [for (final d in debts) '${d.debtor}, ${d.creditor}'];
  expect(order, [...order]..sort(), reason: reason);
}

void main() {
  test('Debt has equality and a text for logs', () {
    final debt = _debt('ben', 'ana', 100);

    expect(debt, _debt('ben', 'ana', 100));
    expect(debt.hashCode, _debt('ben', 'ana', 100).hashCode);
    expect(debt, isNot(_debt('ana', 'ben', 100)));
    expect(debt, isNot(_debt('ben', 'cem', 100)));
    expect(debt, isNot(_debt('ben', 'ana', 101)));
    expect('$debt', 'Debt(ben owes ana Money(100, EUR))');
  });

  group('the Lisbon trip', () {
    test('has the balances of the design', () {
      expect(netBalances(_lisbon, currency: 'EUR'), {
        'ansh': Money(18240, 'EUR'),
        'jonas': Money(-5040, 'EUR'),
        'lena': Money(-6600, 'EUR'),
        'priya': Money(-6600, 'EUR'),
      });
    });

    test('shows who paid for whom with simplify off', () {
      expect(groupDebts(_lisbon, currency: 'EUR', simplify: false), [
        _debt('jonas', 'ansh', 5820),
        _debt('lena', 'ansh', 6210),
        _debt('lena', 'jonas', 390),
        _debt('priya', 'ansh', 6210),
        _debt('priya', 'jonas', 390),
      ]);
    });

    test('needs three payments with simplify on', () {
      expect(groupDebts(_lisbon, currency: 'EUR', simplify: true), [
        _debt('jonas', 'ansh', 5040),
        _debt('lena', 'ansh', 6600),
        _debt('priya', 'ansh', 6600),
      ]);
    });
  });

  group('pairwiseDebts', () {
    test('of nothing is empty', () => expect(_pairwise([]), isEmpty));

    test('nets both directions of a pair', () {
      final dinner = _expense({'ana': 3000}, {'ana': 1500, 'ben': 1500});
      final taxi = _expense({'ben': 1000}, {'ana': 500, 'ben': 500});

      expect(_pairwise([dinner, taxi]), [_debt('ben', 'ana', 1000)]);
      expect(_pairwise([dinner, taxi, taxi, taxi]), isEmpty);
      expect(_pairwise([taxi]), [_debt('ana', 'ben', 500)]);
    });

    test('shares a debt over several payers by what they are owed', () {
      expect(
        _pairwise([
          _expense(
            {'ana': 6000, 'ben': 4000},
            {'ana': 2500, 'ben': 2500, 'cem': 2500, 'dia': 2500},
          ),
        ]),
        [
          _debt('cem', 'ana', 1750),
          _debt('cem', 'ben', 750),
          _debt('dia', 'ana', 1750),
          _debt('dia', 'ben', 750),
        ],
      );
    });

    test('a payer covers their own share first', () {
      // Ben paid less than his share, so he owes the rest and nobody owes him.
      expect(
        _pairwise([
          _expense(
            {'ana': 8000, 'ben': 1000},
            {'ana': 3000, 'ben': 3000, 'cem': 3000},
          ),
        ]),
        [_debt('ben', 'ana', 2000), _debt('cem', 'ana', 3000)],
      );
    });

    test('gives every payer exactly what they are owed', () {
      // Rounding each debt on its own would give 7 and 3 instead of 5 and 5.
      final debts = _pairwise([
        _expense(
          {'ana': 5, 'ben': 5},
          {'cem': 3, 'dia': 3, 'eli': 3, 'fay': 1},
        ),
      ]);

      expect(debts, [
        _debt('cem', 'ana', 2),
        _debt('cem', 'ben', 1),
        _debt('dia', 'ana', 1),
        _debt('dia', 'ben', 2),
        _debt('eli', 'ana', 2),
        _debt('eli', 'ben', 1),
        _debt('fay', 'ben', 1),
      ]);
    });

    test('a payment changes only the debt of its two people', () {
      expect(_pairwise([..._lisbon, _payment('lena', 'ansh', 6210)]), [
        _debt('jonas', 'ansh', 5820),
        _debt('lena', 'jonas', 390),
        _debt('priya', 'ansh', 6210),
        _debt('priya', 'jonas', 390),
      ]);
      expect(
        _pairwise([..._lisbon, _payment('lena', 'ansh', 7000)]),
        contains(_debt('ansh', 'lena', 790)),
      );
    });

    test('an undone payment restores the debts', () {
      expect(
        _pairwise([
          ..._lisbon,
          _payment('lena', 'ansh', 5000),
          _payment('ansh', 'lena', 5000),
        ]),
        _pairwise(_lisbon),
      );
    });

    test('people with a zero balance can still owe each other', () {
      final circle = [
        _expense({'ana': 100}, {'ben': 100}),
        _expense({'ben': 100}, {'cem': 100}),
        _expense({'cem': 100}, {'ana': 100}),
      ];

      expect(_pairwise(circle), [
        _debt('ana', 'cem', 100),
        _debt('ben', 'ana', 100),
        _debt('cem', 'ben', 100),
      ]);
      expect(_simplified(circle), isEmpty);
    });

    test('is exact for the largest amounts', () {
      const max = Money.maxAmountMinor;

      expect(
        _pairwise([
          _expense(
            {'ana': max - 2, 'ben': 2},
            {'cem': max ~/ 2 + 1, 'dia': max ~/ 2},
          ),
        ]),
        [
          _debt('cem', 'ana', max ~/ 2),
          _debt('cem', 'ben', 1),
          _debt('dia', 'ana', max ~/ 2 - 1),
          _debt('dia', 'ben', 1),
        ],
      );
      final large = _expense({'ana': max}, {'ben': max});
      final back = _expense({'ben': max}, {'ana': max});
      final small = _expense({'ana': 1}, {'ben': 1});
      expect(_pairwise([large, small, small, back]), [_debt('ben', 'ana', 2)]);
      expect(() => _pairwise([large, small]), throwsRangeError);
    });

    test('rejects a second currency', () {
      expect(
        () => _pairwise([
          ..._lisbon,
          _expense({'ansh': 100}, {'lena': 100}, currency: 'USD'),
        ]),
        throwsA(
          isA<MixedCurrenciesException>()
              .having((e) => e.expected, 'expected', 'EUR')
              .having((e) => e.found, 'found', 'USD'),
        ),
      );
    });

    test('cannot be changed', () {
      expect(() => _pairwise(_lisbon).clear(), throwsUnsupportedError);
    });

    test('adds up to the balances for 1,000 random groups', () {
      final random = Random(20261224); // fixed seed: the same cases every run
      for (var i = 0; i < 1000; i++) {
        final entries = _randomEntries(random, _randomMembers(random));
        final debts = _pairwise(entries);

        _expectSettles(
          debts,
          netBalances(entries, currency: 'EUR'),
          'case $i: $debts',
        );
        expect(_pairwise(entries..shuffle(random)), debts, reason: 'case $i');
      }
    });

    test('stays close to the exact proportion for 1,000 random expenses', () {
      final random = Random(20261225); // fixed seed: the same cases every run
      for (var i = 0; i < 1000; i++) {
        final entries = _randomEntries(random, _randomMembers(random));
        if (entries.isEmpty) continue;
        final nets = {
          for (final MapEntry(key: member, value: net)
              in entries.first.nets.entries)
            member: net.amountMinor,
        };
        final total = nets.values
            .where((net) => net > 0)
            .fold(0, (a, b) => a + b);
        for (final Debt(:debtor, :creditor, :amount) in _pairwise([
          entries.first,
        ])) {
          // The exact debt is debt * credit / total. Both sides are multiplied by the total here.
          final off =
              BigInt.from(amount.amountMinor) * BigInt.from(total) -
              BigInt.from(-nets[debtor]!) * BigInt.from(nets[creditor]!);
          expect(
            off.abs() < BigInt.from(2 * total),
            isTrue,
            reason: 'case $i: $debtor owes $creditor $amount of $nets',
          );
        }
      }
    });
  });

  group('simplifiedDebts', () {
    test('of settled people is empty', () {
      expect(simplifiedDebts({}), isEmpty);
      expect(simplifiedDebts(_money({'ana': 0, 'ben': 0})), isEmpty);
    });

    test('lets the largest debtor pay the largest creditor first', () {
      expect(
        simplifiedDebts(
          _money({'ana': 700, 'ben': 300, 'cem': -600, 'dia': -400}),
        ),
        [
          _debt('cem', 'ana', 600),
          _debt('dia', 'ana', 100),
          _debt('dia', 'ben', 300),
        ],
      );
    });

    test('breaks ties by member id, whatever the order of the map', () {
      final expected = [_debt('cem', 'ana', 500), _debt('dia', 'ben', 500)];

      expect(
        simplifiedDebts(
          _money({'ana': 500, 'ben': 500, 'cem': -500, 'dia': -500}),
        ),
        expected,
      );
      expect(
        simplifiedDebts(
          _money({'dia': -500, 'cem': -500, 'ana': 500, 'ben': 500}),
        ),
        expected,
      );
    });

    test('works for the largest amounts', () {
      const max = Money.maxAmountMinor;

      expect(
        simplifiedDebts(
          _money({'ana': max, 'ben': max, 'cem': -max, 'dia': -max}),
        ),
        [_debt('cem', 'ana', max), _debt('dia', 'ben', max)],
      );
    });

    test('rejects balances that do not add up to zero', () {
      for (final ben in [-499, -501]) {
        expect(
          () => simplifiedDebts(_money({'ana': 500, 'ben': ben})),
          throwsArgumentError,
          reason: '$ben',
        );
      }
    });

    test('rejects a second currency', () {
      expect(
        () =>
            simplifiedDebts({'ana': Money(5, 'EUR'), 'ben': Money(-5, 'INR')}),
        throwsA(isA<MixedCurrenciesException>()),
      );
    });

    test('cannot be changed', () {
      expect(() => _simplified(_lisbon).clear(), throwsUnsupportedError);
    });

    test('settles 1,000 random groups with at most n - 1 payments', () {
      final random = Random(20261226); // fixed seed: the same cases every run
      for (var i = 0; i < 1000; i++) {
        final entries = _randomEntries(random, _randomMembers(random));
        final balances = netBalances(entries, currency: 'EUR');
        final debts = simplifiedDebts(balances);
        final reason = 'case $i: $debts';

        _expectSettles(debts, balances, reason);
        expect(
          debts.length,
          lessThanOrEqualTo(max(0, balances.length - 1)),
          reason: reason,
        );
        expect(_simplified(entries..shuffle(random)), debts, reason: reason);
      }
    });
  });

  group('friendBalance', () {
    // The same two people have other member ids in every group.
    final SharedGroup lisbon = (
      debts: groupDebts(_lisbon, currency: 'EUR', simplify: false),
      me: 'ansh',
      friend: 'lena',
    );
    final SharedGroup flat = (
      debts: _pairwise([
        _expense({'lena flat': 9240}, {'lena flat': 4620, 'ansh flat': 4620}),
      ]),
      me: 'ansh flat',
      friend: 'lena flat',
    );
    final SharedGroup football = (
      debts: pairwiseDebts([
        _expense({'a': 1200}, {'l': 1200}, currency: 'GBP'),
      ], currency: 'GBP'),
      me: 'a',
      friend: 'l',
    );

    test('adds up all groups, each currency apart', () {
      expect(friendBalance([lisbon, football, flat]), [
        Money(6210 - 4620, 'EUR'),
        Money(1200, 'GBP'),
      ]);
    });

    test('is the opposite for the friend', () {
      expect(
        friendBalance([
          for (final (:debts, :me, :friend) in [lisbon, football, flat])
            (debts: debts, me: friend, friend: me),
        ]),
        [Money(4620 - 6210, 'EUR'), Money(-1200, 'GBP')],
      );
    });

    test('shows the part of one group', () {
      expect(friendBalance([flat]), [Money(-4620, 'EUR')]);
    });

    test('follows the simplify setting of the group', () {
      expect(
        friendBalance([
          (
            debts: groupDebts(_lisbon, currency: 'EUR', simplify: true),
            me: 'jonas',
            friend: 'lena',
          ),
        ]),
        isEmpty,
      );
    });

    test('is empty without groups or debts', () {
      expect(friendBalance([]), isEmpty);
      expect(friendBalance([(debts: [], me: 'a', friend: 'l')]), isEmpty);
    });
  });

  test('gives the same debts on the phone and in the browser', () {
    // check.sh runs this on the Dart VM and as JavaScript. Both must reach this number.
    final random = Random(20261227);
    var hash = 0;
    for (var i = 0; i < 1000; i++) {
      final entries = _randomEntries(random, _randomMembers(random));
      for (final debt in [..._pairwise(entries), ..._simplified(entries)]) {
        final text = '${debt.debtor}, ${debt.creditor}, ${debt.amount}';
        for (final unit in text.codeUnits) {
          hash = (hash * 31 + unit) % 1000000007;
        }
      }
    }

    expect(hash, 152635599);
  });

  test('5,000 expenses of 10 members are fast enough for every change', () {
    final members = [for (var n = 0; n < 10; n++) 'member $n'];
    final watch = Stopwatch()..start();
    final entries = [
      for (var i = 0; i < 5000; i++)
        // Several payers are the slow case.
        _expense(
          {for (var n = 0; n < 3; n++) members[(i + n) % 10]: 10001},
          {
            for (final (n, member) in members.indexed)
              member: n < 3 ? 3001 : 3000,
          },
        ),
    ];
    _simplified(entries);
    _pairwise(entries);

    // It takes about 70 ms. The limit is far above that, for a busy computer.
    expect(watch.elapsedMilliseconds, lessThan(2000));
  });
}
