import 'dart:math';

import 'package:expense_core/expense_core.dart';
import 'package:test/test.dart';

const _max = Money.maxAmountMinor;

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

Map<String, int> _nets(Iterable<LedgerEntry> entries) => {
  for (final MapEntry(key: member, value: net) in netBalances(
    entries,
    currency: 'EUR',
  ).entries)
    member: net.amountMinor,
};

void main() {
  group('an expense', () {
    test('changes each balance by paid minus owed', () {
      final entry = _expense({'ana': 3000}, {'ana': 1500, 'ben': 1500});

      expect(entry.currency, 'EUR');
      expect(entry.nets, _money({'ana': 1500, 'ben': -1500}));
    });

    test('can be paid by somebody who takes no part', () {
      expect(
        _expense({'ana': 900}, {'ben': 400, 'cem': 500}).nets,
        _money({'ana': 900, 'ben': -400, 'cem': -500}),
      );
    });

    test('of one person changes nothing', () {
      expect(
        _nets([
          _expense({'ana': 900}, {'ana': 900}),
        ]),
        {'ana': 0},
      );
    });

    test('is rejected when paid or owed is not the total, with all sums', () {
      LedgerEntry entry(Map<String, int> paid, Map<String, int> owed) =>
          LedgerEntry.expense(
            total: Money(1000, 'EUR'),
            paid: _money(paid),
            owed: _money(owed),
          );
      Matcher throwsUnbalanced(int paid, int owed) => throwsA(
        isA<UnbalancedExpenseException>()
            .having((e) => e.total, 'total', Money(1000, 'EUR'))
            .having((e) => e.paid, 'paid', Money(paid, 'EUR'))
            .having((e) => e.owed, 'owed', Money(owed, 'EUR'))
            .having(
              (e) => '$e',
              'text',
              'UnbalancedExpenseException: total Money(1000, EUR), '
                  'paid Money($paid, EUR), owed Money($owed, EUR)',
            ),
      );

      expect(
        () => entry({'ana': 700, 'ben': 300}, {'ana': 500, 'ben': 499}),
        throwsUnbalanced(1000, 999),
      );
      expect(
        () => entry({'ana': 999}, {'ana': 500, 'ben': 500}),
        throwsUnbalanced(999, 1000),
      );
      // Paid and owed are equal here, but part of the expense is missing.
      expect(
        () => entry({'ana': 700}, {'ana': 700}),
        throwsUnbalanced(700, 700),
      );
      expect(() => entry({}, {}), throwsUnbalanced(0, 0));
    });

    test('is rejected when it has a second currency', () {
      final euro = {'ana': Money(100, 'EUR')};
      final rupee = {'ana': Money(100, 'INR')};

      for (final (paid, owed) in [(euro, rupee), (rupee, euro)]) {
        expect(
          () => LedgerEntry.expense(
            total: Money(100, 'EUR'),
            paid: paid,
            owed: owed,
          ),
          throwsA(
            isA<MixedCurrenciesException>()
                .having((e) => e.expected, 'expected', 'EUR')
                .having((e) => e.found, 'found', 'INR'),
          ),
        );
      }
    });

    test('is rejected when an amount is negative', () {
      expect(
        () => _expense({'ana': 1100, 'ben': -100}, {'ana': 1000}),
        throwsRangeError,
      );
      expect(
        () => _expense({'ana': 1000}, {'ana': 1100, 'ben': -100}),
        throwsRangeError,
      );
    });

    test('can be as large as Money, and not larger', () {
      expect(
        _expense({'ana': _max - 1, 'ben': 1}, {'cem': _max}).nets['cem'],
        Money(-_max, 'EUR'),
      );
      expect(
        () => _expense({'ana': _max}, {'cem': _max, 'dia': 1}),
        throwsRangeError,
      );
    });

    test('does not change when the given maps change later', () {
      final paid = _money({'ana': 100});
      final owed = _money({'ben': 100});
      final entry = LedgerEntry.expense(
        total: Money(100, 'EUR'),
        paid: paid,
        owed: owed,
      );
      paid.clear();
      owed.clear();

      expect(entry.nets, _money({'ana': 100, 'ben': -100}));
      expect(entry.nets.clear, throwsUnsupportedError);
    });
  });

  group('an expense for one member', () {
    LedgerEntry forAna({int? paid, int? owed}) => LedgerEntry.expenseOfOne(
      'ana',
      total: Money(3000, 'EUR'),
      paid: paid == null ? null : Money(paid, 'EUR'),
      owed: owed == null ? null : Money(owed, 'EUR'),
    );

    test('changes their balance like the whole expense', () {
      final whole = _expense(
        {'ana': 700, 'ben': 2300},
        {'ana': 1000, 'cem': 2000},
      );

      expect(forAna(paid: 700, owed: 1000).nets, {
        'ana': whole.nets['ana'],
        LedgerEntry.others: Money(300, 'EUR'),
      });
      expect(forAna(owed: 1000).nets['ana'], Money(-1000, 'EUR'));
      expect(forAna(paid: 3000).nets['ana'], Money(3000, 'EUR'));
      expect(forAna().nets['ana'], Money(0, 'EUR'));
    });

    test('is rejected with more than the total, or less than nothing', () {
      expect(() => forAna(paid: 3001), throwsRangeError);
      expect(() => forAna(owed: -1), throwsRangeError);
    });
  });

  group('a payment', () {
    test('moves the balances of both people', () {
      final entry = _payment('ben', 'ana', 1500);

      expect(entry.currency, 'EUR');
      expect(entry.nets, _money({'ben': 1500, 'ana': -1500}));
      expect(entry.nets.clear, throwsUnsupportedError);
    });

    test('of nothing is rejected', () {
      for (final amount in [0, -1]) {
        expect(
          () => _payment('ben', 'ana', amount),
          throwsA(
            isA<InvalidPaymentException>().having(
              (e) => e.issue,
              'issue',
              PaymentIssue.notPositive,
            ),
          ),
        );
      }
    });

    test('to yourself is rejected', () {
      expect(
        () => _payment('ana', 'ana', 100),
        throwsA(
          isA<InvalidPaymentException>()
              .having((e) => e.issue, 'issue', PaymentIssue.samePerson)
              .having(
                (e) => '$e',
                'text',
                'InvalidPaymentException: samePerson',
              ),
        ),
      );
    });
  });

  group('netBalances', () {
    final dinner = _expense({'ana': 3000}, {'ana': 1500, 'ben': 1500});

    test('of nothing is empty', () => expect(_nets([]), isEmpty));

    test('paying back brings both sides to zero', () {
      expect(_nets([dinner]), {'ana': 1500, 'ben': -1500});
      expect(_nets([dinner, _payment('ben', 'ana', 1500)]), {
        'ana': 0,
        'ben': 0,
      });
    });

    test('paying a part leaves the rest', () {
      expect(_nets([dinner, _payment('ben', 'ana', 1000)]), {
        'ana': 500,
        'ben': -500,
      });
    });

    test('paying too much turns the debt around', () {
      expect(_nets([dinner, _payment('ben', 'ana', 2000)]), {
        'ana': -500,
        'ben': 500,
      });
    });

    test('an undone payment leaves no trace', () {
      expect(
        _nets([
          dinner,
          _payment('ben', 'ana', 1500),
          _payment('ana', 'ben', 1500),
        ]),
        _nets([dinner]),
      );
    });

    test('a payment stays when its expense is deleted', () {
      expect(_nets([_payment('ben', 'ana', 1500)]), {
        'ana': -1500,
        'ben': 1500,
      });
    });

    test('is sorted by member id and cannot be changed', () {
      final nets = netBalances([
        _expense({'cem': 300}, {'ben': 100, 'ana': 100, 'cem': 100}),
      ], currency: 'EUR');

      expect(nets.keys, ['ana', 'ben', 'cem']);
      expect(() => nets.remove('ana'), throwsUnsupportedError);
    });

    test('a placeholder who gets another id keeps the balance', () {
      List<LedgerEntry> entries(String ben) => [
        _expense({'ana': 1000}, {'ana': 334, ben: 333, 'cem': 333}),
        _expense({ben: 500}, {'ana': 250, ben: 250}),
        _payment('cem', ben, 100),
      ];
      final before = _nets(entries('ben'));
      final after = _nets(entries('zoe'));

      expect(after['zoe'], before['ben']);
      expect(after..remove('zoe'), before..remove('ben'));
    });

    test('rejects a second currency and names both', () {
      expect(
        () => netBalances([
          dinner,
          _expense({'ana': 100}, {'ben': 100}, currency: 'INR'),
        ], currency: 'EUR'),
        throwsA(
          isA<MixedCurrenciesException>()
              .having((e) => e.expected, 'expected', 'EUR')
              .having((e) => e.found, 'found', 'INR')
              .having(
                (e) => '$e',
                'text',
                'MixedCurrenciesException: expected EUR, found INR',
              ),
        ),
      );
    });

    test('stays exact when a sum passes 2^53 on the way', () {
      final large = _expense({'ana': _max}, {'ben': _max});
      final back = _expense({'ben': _max}, {'ana': _max});
      final small = _expense({'ana': 1}, {'ben': 1});

      expect(_nets([large, small, small, back]), {'ana': 2, 'ben': -2});
    });

    test('rejects a balance that Money cannot hold', () {
      final large = _expense({'ana': _max}, {'ben': _max});

      expect(() => _nets([large, large]), throwsRangeError);
      expect(() => _nets(List.filled(3000, large)), throwsRangeError);
    });

    test('is right for 1,000 random groups', () {
      final random = Random(20261223); // fixed seed: the same cases every run
      for (var i = 0; i < 1000; i++) {
        final members = List.generate(1 + random.nextInt(8), (n) => 'm$n');
        String anyone() => members[random.nextInt(members.length)];
        final expected = {for (final member in members) member: 0};
        final entries = <LedgerEntry>[];
        for (var n = random.nextInt(20); n > 0; n--) {
          final paid = <String, int>{};
          final owed = <String, int>{};
          // Every step adds the same amount to both sides, so they stay equal.
          for (var steps = 1 + random.nextInt(8); steps > 0; steps--) {
            final amount = random.nextInt(1000000);
            final payer = anyone();
            final eater = anyone();
            paid[payer] = (paid[payer] ?? 0) + amount;
            owed[eater] = (owed[eater] ?? 0) + amount;
            expected[payer] = expected[payer]! + amount;
            expected[eater] = expected[eater]! - amount;
          }
          entries.add(_expense(paid, owed));
        }
        if (members.length > 1) {
          final amount = 1 + random.nextInt(1000000);
          entries.add(_payment('m0', 'm1', amount));
          expected['m0'] = expected['m0']! + amount;
          expected['m1'] = expected['m1']! - amount;
        }

        final nets = _nets(entries);
        for (final member in members) {
          expect(nets[member] ?? 0, expected[member], reason: 'case $i');
        }
        expect(nets.values.fold(0, (a, b) => a + b), 0, reason: 'case $i');
        expect(_nets(entries..shuffle(random)), nets, reason: 'case $i');
      }
    });
  });

  group('openBalanceOf', () {
    final nets = netBalances([
      _expense({'ana': 3000}, {'ana': 1500, 'ben': 1500}),
      _expense({'cem': 800}, {'cem': 800}),
    ], currency: 'EUR');

    test('is the amount that has to be settled first', () {
      expect(openBalanceOf('ana', nets), Money(1500, 'EUR'));
      expect(openBalanceOf('ben', nets), Money(-1500, 'EUR'));
    });

    test('is null for a member who may leave', () {
      expect(openBalanceOf('cem', nets), isNull);
      expect(openBalanceOf('new, no expense yet', nets), isNull);
    });
  });

  group('sumPerCurrency', () {
    test('keeps currencies apart, sorted by code', () {
      expect(
        sumPerCurrency([
          Money(500, 'INR'),
          Money(18240, 'EUR'),
          Money(-4620, 'EUR'),
          Money(1200, 'EUR'),
        ]),
        [Money(14820, 'EUR'), Money(500, 'INR')],
      );
    });

    test('leaves out what adds up to zero', () {
      expect(sumPerCurrency([]), isEmpty);
      expect(
        sumPerCurrency([Money(5, 'EUR'), Money(7, 'USD'), Money(-5, 'EUR')]),
        [Money(7, 'USD')],
      );
    });

    test('is exact beyond 2^53 on the way, and rejects a larger result', () {
      final max = Money(_max, 'EUR');

      expect(sumPerCurrency([max, Money(2, 'EUR'), Money(-_max, 'EUR')]), [
        Money(2, 'EUR'),
      ]);
      expect(() => sumPerCurrency([max, Money(1, 'EUR')]), throwsRangeError);
    });

    test('cannot be changed', () {
      expect(
        () => sumPerCurrency([Money(5, 'EUR')]).clear(),
        throwsUnsupportedError,
      );
    });
  });

  group('totalOfGroups', () {
    Money eur(int minor) => Money(minor, 'EUR');

    void expectTotal(
      List<Money?> balances,
      List<Money> amounts, {
      required bool isPartial,
    }) {
      final total = totalOfGroups(balances);
      expect(total.amounts, amounts);
      expect(total.isPartial, isPartial);
    }

    test('adds up like sumPerCurrency', () {
      expectTotal([], [], isPartial: false);
      expectTotal(
        [Money(7, 'USD'), eur(500), eur(-20), Money(-7, 'USD')],
        [eur(480)],
        isPartial: false,
      );
    });

    test('leaves out a group without a balance, and says so', () {
      expectTotal([eur(500), null], [eur(500)], isPartial: true);
      expectTotal([null], [], isPartial: true);
    });

    test('is exact when a sum passes the limit only on the way', () {
      expectTotal(
        [eur(_max - 5), eur(100), eur(1 - _max)],
        [eur(96)],
        isPartial: false,
      );
      expectTotal([eur(_max)], [eur(_max)], isPartial: false);
    });

    test('leaves out only the currency that does not fit', () {
      for (final sign in [1, -1]) {
        expectTotal(
          [eur(sign * _max), Money(_max, 'JPY'), eur(sign)],
          [Money(_max, 'JPY')],
          isPartial: true,
        );
      }
    });

    test('cannot be changed', () {
      expect(totalOfGroups([eur(5)]).amounts.clear, throwsUnsupportedError);
    });
  });
}
