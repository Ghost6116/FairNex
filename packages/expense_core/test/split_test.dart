import 'package:expense_core/expense_core.dart';
import 'package:test/test.dart';

/// With three people, an equal split of these expenses starts at the first, second and third
/// person.
const _startsAt = [
  '6f1c2a34-0000-4000-8000-000000000003',
  '6f1c2a34-0000-4000-8000-000000000005',
  '6f1c2a34-0000-4000-8000-000000000001',
];

Money _eur(int amountMinor) => Money(amountMinor, 'EUR');

Map<String, Money> _euros(Map<String, int> amounts) =>
    amounts.map((memberId, amount) => MapEntry(memberId, _eur(amount)));

SplitItem _item(int amountMinor, Set<String> memberIds) =>
    SplitItem(label: '', amount: _eur(amountMinor), memberIds: memberIds);

SplitResult _split(int total, SplitInput input, {String? id}) => computeSplit(
  expenseId: id ?? _startsAt[0],
  total: _eur(total),
  input: input,
);

/// The shares in minor units, or a failed test when there are none.
Map<String, int> _owed(int total, SplitInput input, {String? id}) => {
  for (final share in _shares(total, input, id: id))
    share.memberId: share.owed.amountMinor,
};

List<SplitShare> _shares(int total, SplitInput input, {String? id}) {
  final result = _split(total, input, id: id);
  expect(result, isA<ValidSplit>());
  return (result as ValidSplit).shares;
}

Set<String> _people(int count) => {for (var i = 0; i < count; i++) 'm$i'};

Matcher _amountsLeft(int left) => isA<AmountsDoNotAddUp>().having(
  (problem) => problem.left,
  'left',
  _eur(left),
);

void main() {
  group('equal', () {
    final three = EqualSplit(const {'c', 'a', 'b'});

    test('the expense id decides who pays the leftover cent', () {
      expect(_owed(10000, three, id: _startsAt[0]), {
        'a': 3334,
        'b': 3333,
        'c': 3333,
      });
      expect(_owed(10000, three, id: _startsAt[1]), {
        'a': 3333,
        'b': 3334,
        'c': 3333,
      });
      expect(_owed(10000, three, id: _startsAt[2]), {
        'a': 3333,
        'b': 3333,
        'c': 3334,
      });
    });

    test('goes round after the last person', () {
      expect(_owed(5, three, id: _startsAt[2]), {'a': 2, 'b': 1, 'c': 2});
    });

    test('leaves someone with zero when there are too few units', () {
      expect(_owed(1, three), {'a': 1, 'b': 0, 'c': 0});
    });

    test('works for one person and for currencies without cents', () {
      expect(_owed(999, EqualSplit(const {'a'})), {'a': 999});

      final yen = computeSplit(
        expenseId: _startsAt[0],
        total: Money(1000, 'JPY'),
        input: three,
      );
      expect((yen as ValidSplit).shares.map((share) => share.owed), [
        Money(334, 'JPY'),
        Money(333, 'JPY'),
        Money(333, 'JPY'),
      ]);
    });

    test('stores no weight and sorts by member id', () {
      final shares = _shares(300, three);

      expect(shares.map((share) => share.memberId), ['a', 'b', 'c']);
      expect(shares.map((share) => share.weight), everyElement(isNull));
    });
  });

  group('exact', () {
    test('takes the typed amounts, also zero', () {
      final input = ExactSplit(_euros({'b': 700, 'a': 300, 'c': 0}));

      expect(_owed(1000, input), {'a': 300, 'b': 700, 'c': 0});
      expect(_shares(1000, input).first.weight, isNull);
    });

    test('says how much is left or too much', () {
      final input = ExactSplit(_euros({'a': 300, 'b': 200}));

      expect(_split(1000, input), _amountsLeft(500));
      expect(_split(499, input), _amountsLeft(-1));
    });

    test('rejects a negative amount', () {
      expect(() => ExactSplit(_euros({'a': 10, 'b': -1})), throwsRangeError);
    });
  });

  group('percent', () {
    Matcher left(int basisPoints) => isA<PercentDoesNotAddUp>().having(
      (problem) => problem.leftBasisPoints,
      'leftBasisPoints',
      basisPoints,
    );

    test('gives leftover units to the largest cut-off fractions', () {
      final input = PercentSplit(const {'a': 3333, 'b': 3333, 'c': 3334});

      expect(_owed(10000, input), {'a': 3333, 'b': 3333, 'c': 3334});
      // The ideal shares are 3.333, 3.333 and 3.334.
      expect(_owed(10, input), {'a': 3, 'b': 3, 'c': 4});
    });

    test('equal fractions go by member id, whatever the expense id is', () {
      final input = PercentSplit(const {'b': 5000, 'a': 5000});

      for (final id in _startsAt) {
        expect(_owed(101, input, id: id), {'a': 51, 'b': 50});
      }
    });

    test('stores the basis points', () {
      final input = PercentSplit(const {'a': 10000, 'b': 0});

      expect(_shares(5, input).map((share) => share.weight), [10000, 0]);
    });

    test('says how many basis points are left or too many', () {
      expect(_split(100, PercentSplit(const {'a': 9999})), left(1));
      expect(
        _split(100, PercentSplit(const {'a': 5000, 'b': 7500})),
        left(-2500),
      );
    });

    test('rejects a negative percentage', () {
      expect(() => PercentSplit(const {'a': 10001, 'b': -1}), throwsRangeError);
    });

    test('rejects a percentage that is far too high', () {
      expect(
        _split(100, PercentSplit(const {'a': maxBasisPoints})),
        left(10000 - maxBasisPoints),
      );
      expect(
        () => PercentSplit(const {'a': maxBasisPoints + 1}),
        throwsRangeError,
      );
      // On a phone 4 * 2^62 wraps round to 0, and the split would look complete.
      const huge = 0x4000000000000000;
      expect(
        () => PercentSplit(const {
          'a': huge,
          'b': huge,
          'c': huge,
          'd': huge,
          'e': 10000,
        }),
        throwsRangeError,
      );
    });
  });

  group('shares', () {
    test('splits in proportion and stores the shares', () {
      final input = SharesSplit(const {'a': 2, 'b': 1, 'c': 0});

      expect(_owed(1000, input), {'a': 667, 'b': 333, 'c': 0});
      expect(_shares(1000, input).map((share) => share.weight), [2, 1, 0]);
    });

    test('says when nobody has a share', () {
      expect(_split(100, SharesSplit(const {'a': 0, 'b': 0})), isA<NoShares>());
    });

    test('has a highest number of shares', () {
      expect(_owed(100, SharesSplit(const {'a': maxShares, 'b': maxShares})), {
        'a': 50,
        'b': 50,
      });
      expect(
        _split(100, SharesSplit(const {'a': 1, 'b': maxShares + 1})),
        isA<TooManyShares>().having((p) => p.memberId, 'memberId', 'b'),
      );
    });

    test('rejects a negative number', () {
      expect(() => SharesSplit(const {'a': 2, 'b': -1}), throwsRangeError);
    });
  });

  group('adjustment', () {
    test('adds to an equal split of the rest', () {
      // 10.00 - 1.50 = 8.50 is split equally; the leftover cent goes to b.
      final input = AdjustmentSplit(_euros({'a': 250, 'b': -100, 'c': 0}));

      expect(_owed(1000, input, id: _startsAt[1]), {
        'a': 533,
        'b': 184,
        'c': 283,
      });
      expect(_shares(1000, input).map((s) => s.weight), [250, -100, 0]);
    });

    test('one person can owe everything', () {
      expect(_owed(1000, AdjustmentSplit(_euros({'a': 1000, 'b': 0}))), {
        'a': 1000,
        'b': 0,
      });
    });

    test('says by how much the adjustments are above the total', () {
      expect(
        _split(1000, AdjustmentSplit(_euros({'a': 1100, 'b': 0}))),
        isA<AdjustmentsTooHigh>().having((p) => p.left, 'left', _eur(-100)),
      );
    });

    test('says who would owe less than nothing', () {
      expect(
        _split(3000, AdjustmentSplit(_euros({'a': -2000, 'b': 0, 'c': 0}))),
        // 16.66 - 20.00. Without the leftover cents, so that the id does not matter.
        isA<NegativeShares>().having((p) => p.owed, 'owed', {'a': _eur(-334)}),
      );

      // The equal part is 40, so b owes zero, which is fine.
      final result = _split(
        30,
        AdjustmentSplit(_euros({'a': -50, 'b': -40, 'c': 0})),
      );
      final owed = (result as NegativeShares).owed;
      expect(owed, {'a': _eur(-10)});
      expect(owed.clear, throwsUnsupportedError);
    });

    test('is possible or not whatever the expense id is', () {
      // The exact share of a is -0.33 cents. A leftover cent would lift it to zero for some ids.
      final below = AdjustmentSplit(_euros({'a': -501, 'b': 0, 'c': 0}));
      final justEnough = AdjustmentSplit(_euros({'a': -500, 'b': 0, 'c': 0}));

      for (final id in _startsAt) {
        expect(
          _split(1001, below, id: id),
          isA<NegativeShares>().having((p) => p.owed, 'owed', {'a': _eur(-1)}),
          reason: id,
        );
        expect(_owed(1001, justEnough, id: id)['a'], isNonNegative);
      }
    });
  });

  group('itemized', () {
    test('shares tax and tip in proportion to the items', () {
      final input = ItemizedSplit([
        _item(1200, const {'a', 'b'}),
        _item(2000, const {'a', 'b', 'c'}),
        _item(750, const {'c'}),
      ]);

      expect(_owed(4500, input), {'a': 1443, 'b': 1443, 'c': 1614});
      expect(_shares(4500, input).first.weight, isNull);
    });

    test('shares a discount in proportion to the items', () {
      final input = ItemizedSplit([
        _item(3000, const {'a'}),
        _item(1000, const {'b'}),
      ]);

      expect(_owed(2000, input), {'a': 1500, 'b': 500});
    });

    test('rounds once, not once for each item', () {
      final input = ItemizedSplit([
        for (var i = 0; i < 10; i++) _item(100, const {'a', 'b', 'c'}),
      ]);

      expect(_owed(1000, input), {'a': 334, 'b': 333, 'c': 333});
    });

    test('keeps the label and the order of the items', () {
      final input = ItemizedSplit([
        SplitItem(label: 'Wine', amount: _eur(2000), memberIds: const {'b'}),
        SplitItem(label: 'Pizza', amount: _eur(900), memberIds: const {'a'}),
      ]);

      expect(input.items.map((item) => item.label), ['Wine', 'Pizza']);
      expect(input.memberIds, ['a', 'b']);
    });

    test('says which item is not finished', () {
      final good = _item(100, const {'a'});

      expect(_split(100, ItemizedSplit(const [])), isA<NoItems>());
      expect(
        _split(
          100,
          ItemizedSplit([
            good,
            _item(0, const {'a'}),
          ]),
        ),
        isA<ItemNotPositive>().having((p) => p.index, 'index', 1),
      );
      expect(
        _split(100, ItemizedSplit([good, good, _item(5, const {})])),
        isA<ItemWithoutPeople>().having((p) => p.index, 'index', 2),
      );
    });

    test('has a highest number of items', () {
      ItemizedSplit items(int count) =>
          ItemizedSplit(List.filled(count, _item(1, const {'a'})));

      expect(_owed(100, items(maxItems)), {'a': 100});
      expect(_split(100, items(maxItems + 1)), isA<TooManyItems>());
    });

    test('is exact for the most people, items and money', () {
      // Item i has i + 1 people, so the parts have the largest common denominator there can be.
      final people = _people(maxParticipants).toList();
      final input = ItemizedSplit([
        for (var i = 0; i < maxItems; i++)
          _item(maxEntryMinor - i, people.take(i + 1).toSet()),
      ]);

      final owed = _owed(maxEntryMinor, input).values;

      expect(owed, hasLength(maxParticipants));
      expect(owed.reduce((a, b) => a + b), maxEntryMinor);
    });
  });

  group('every method', () {
    final inputs = [
      EqualSplit(const {'a'}),
      ExactSplit(_euros({'a': 100})),
      PercentSplit(const {'a': 10000}),
      SharesSplit(const {'a': 1}),
      AdjustmentSplit(_euros({'a': 0})),
      ItemizedSplit([
        _item(100, const {'a'}),
      ]),
    ];

    test('is in this test once, with its name in the database', () {
      expect(inputs.map((input) => input.method.name), [
        'equal',
        'exact',
        'percent',
        'shares',
        'adjustment',
        'itemized',
      ]);
    });

    test('gives the whole total to a single person', () {
      for (final input in inputs) {
        expect(_owed(100, input), {'a': 100}, reason: input.method.name);
      }
    });

    test('needs a total above zero', () {
      for (final input in inputs) {
        expect(_split(0, input), isA<TotalNotPositive>());
        expect(_split(-1, input), isA<TotalNotPositive>());
      }
    });

    test('has a highest total', () {
      const max = maxEntryMinor;

      expect(_owed(max, EqualSplit(const {'a'})), {'a': max});
      for (final input in inputs) {
        expect(_split(max + 1, input), isA<TotalTooLarge>());
      }
    });

    test('has a highest amount for an item and for an adjustment', () {
      const max = maxEntryMinor;
      const all = {'a', 'b'};

      // The rest is a discount.
      expect(_owed(max, ItemizedSplit([_item(max, all), _item(max, all)])), {
        'a': max ~/ 2,
        'b': max ~/ 2,
      });
      expect(
        _split(max, ItemizedSplit([_item(1, all), _item(max + 1, all)])),
        isA<ItemTooLarge>().having((problem) => problem.index, 'index', 1),
      );

      // Everybody owes the same less.
      expect(_owed(2, AdjustmentSplit(_euros({'a': -max, 'b': -max}))), {
        'a': 1,
        'b': 1,
      });
      final tooLarge = isA<AdjustmentTooLarge>().having(
        (problem) => problem.memberId,
        'memberId',
        'b',
      );
      for (final amount in [max + 1, -max - 1, Money.maxAmountMinor]) {
        expect(
          _split(2, AdjustmentSplit(_euros({'a': -max, 'b': amount}))),
          tooLarge,
        );
      }
    });

    test('needs someone who takes part', () {
      final nobody = [
        EqualSplit(const {}),
        ExactSplit(const {}),
        PercentSplit(const {}),
        SharesSplit(const {}),
        AdjustmentSplit(const {}),
      ];
      for (final input in nobody) {
        expect(_split(100, input), isA<NoParticipants>());
      }
    });

    test('has a highest number of people', () {
      expect(
        _owed(100, EqualSplit(_people(maxParticipants))).values,
        List.filled(maxParticipants, 1),
      );
      expect(
        _split(100, EqualSplit(_people(maxParticipants + 1))),
        isA<TooManyParticipants>(),
      );
      expect(
        _split(100, ItemizedSplit([_item(100, _people(maxParticipants + 1))])),
        isA<TooManyParticipants>(),
      );
    });

    test('rejects amounts in another currency', () {
      final dollars = {'a': Money(100, 'USD')};

      expect(() => _split(100, ExactSplit(dollars)), throwsArgumentError);
      expect(() => _split(100, AdjustmentSplit(dollars)), throwsArgumentError);
      expect(
        () => _split(
          100,
          ItemizedSplit([
            SplitItem(
              label: '',
              amount: Money(100, 'USD'),
              memberIds: const {'a'},
            ),
          ]),
        ),
        throwsArgumentError,
      );
    });

    test('cannot be changed from outside', () {
      final typed = {'a': 1};
      final people = {'a'};
      final items = [_item(100, people)];
      final shares = SharesSplit(typed);
      final equal = EqualSplit(people);
      final itemized = ItemizedSplit(items);
      typed['b'] = 1;
      people.add('b');
      items.clear();

      expect(shares.shares, {'a': 1});
      expect(equal.memberIds, ['a']);
      expect(itemized.items.single.memberIds, {'a'});
      expect(() => shares.shares['b'] = 1, throwsUnsupportedError);
      expect(() => equal.memberIds.add('b'), throwsUnsupportedError);
      expect(itemized.items.clear, throwsUnsupportedError);
      expect(
        () => itemized.items.single.memberIds.add('b'),
        throwsUnsupportedError,
      );
      expect(_shares(100, shares).clear, throwsUnsupportedError);
    });
  });

  group('fromStored', () {
    test('needs a weight for percent, shares and adjustment', () {
      for (final method in [
        SplitMethod.percent,
        SplitMethod.shares,
        SplitMethod.adjustment,
      ]) {
        expect(
          () => SplitInput.fromStored(
            method: method,
            shares: [SplitShare(memberId: 'a', owed: _eur(100))],
          ),
          throwsArgumentError,
          reason: method.name,
        );
      }
    });

    test('rejects a negative weight for percent and shares', () {
      for (final method in [SplitMethod.percent, SplitMethod.shares]) {
        expect(
          () => SplitInput.fromStored(
            method: method,
            shares: [SplitShare(memberId: 'a', owed: _eur(100), weight: -1)],
          ),
          throwsArgumentError,
          reason: method.name,
        );
      }
    });
  });

  group('checkPayers', () {
    SplitProblem? check(int total, Map<String, int> paid) =>
        checkPayers(total: _eur(total), paid: _euros(paid));

    test('accepts one or more payers who add up to the total', () {
      expect(check(1000, const {'a': 1000}), isNull);
      expect(check(1000, const {'a': 600, 'z': 400, 'b': 0}), isNull);
    });

    test('says how much is left or too much', () {
      expect(check(1000, const {'a': 600}), _amountsLeft(400));
      expect(check(1000, const {}), _amountsLeft(1000));
      expect(check(1000, const {'a': 600, 'b': 401}), _amountsLeft(-1));
    });

    test('needs a total above zero, up to the highest one', () {
      const max = maxEntryMinor;

      expect(check(0, const {}), isA<TotalNotPositive>());
      expect(check(max, const {'a': max}), isNull);
      expect(check(max + 1, const {'a': max + 1}), isA<TotalTooLarge>());
    });

    test('has a highest number of people', () {
      Map<String, int> each(int count) => {
        for (final p in _people(count)) p: 1,
      };

      expect(check(maxParticipants, each(maxParticipants)), isNull);
      expect(
        check(maxParticipants + 1, each(maxParticipants + 1)),
        isA<TooManyParticipants>(),
      );
    });

    test('rejects a negative amount and another currency', () {
      expect(() => check(5, const {'a': 6, 'b': -1}), throwsRangeError);
      expect(
        () => checkPayers(total: _eur(5), paid: {'a': Money(5, 'USD')}),
        throwsArgumentError,
      );
    });
  });

  group('what is left while someone types', () {
    test('works before there is a total or anyone to split with', () {
      expect(amountLeft(_eur(0), const []), _eur(0));
      expect(amountLeft(_eur(0), [_eur(250)]), _eur(-250));
      expect(amountLeft(_eur(1000), [_eur(250), _eur(1)]), _eur(749));
      expect(basisPointsLeft(const []), 10000);
      expect(basisPointsLeft(const [3333, 3333]), 3334);
      expect(basisPointsLeft(const [9000, 1001]), -1);
    });

    test('is the tax, tip or discount of a receipt', () {
      final items = [
        _item(1200, const {'a'}),
        _item(800, const {}),
      ].map((item) => item.amount);

      expect(amountLeft(_eur(2300), items), _eur(300));
      expect(amountLeft(_eur(1500), items), _eur(-500));
    });
  });
}
