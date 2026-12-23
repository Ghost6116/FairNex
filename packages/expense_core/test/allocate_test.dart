import 'package:expense_core/src/allocate.dart';
import 'package:expense_core/src/money.dart';
import 'package:test/test.dart';

void main() {
  List<int> split(int total, List<int> weights, {int start = 0}) =>
      allocate(total, [for (final w in weights) BigInt.from(w)], start: start);

  test('gives leftover units to the largest cut-off fractions', () {
    // The ideal parts are 1.4, 3.8 and 4.8.
    expect(split(10, [14, 38, 48]), [1, 4, 5]);
  });

  test('serves equal fractions in list order', () {
    expect(split(100, [1, 1, 1]), [34, 33, 33]);
    expect(split(101, [1, 1, 1]), [34, 34, 33]);
  });

  test('starts at the start index and goes round', () {
    expect(split(100, [1, 1, 1], start: 1), [33, 34, 33]);
    expect(split(101, [1, 1, 1], start: 2), [34, 33, 34]);
  });

  test('the start index never beats a larger fraction', () {
    expect(split(10, [14, 38, 48], start: 0), split(10, [14, 38, 48]));
    expect(split(10, [14, 38, 48], start: 2), split(10, [14, 38, 48]));
  });

  test('gives nothing to a weight of 0', () {
    expect(split(5, [0, 1, 0, 1]), [0, 3, 0, 2]);
    expect(split(1, [0, 1], start: 0), [0, 1]);
  });

  test('splits 0', () => expect(split(0, [1, 2]), [0, 0]));

  test('is exact for the largest amount', () {
    // As plain numbers, total * weight is far above 2^53.
    expect(split(Money.maxAmountMinor, [999999, 1000000]), [
      4503597375569556,
      4503601879171435,
    ]);
  });

  test('rejects what it cannot split', () {
    expect(() => split(-1, [1]), throwsRangeError);
    expect(() => split(1, []), throwsArgumentError);
    expect(() => split(1, [0, 0]), throwsArgumentError);
    expect(() => split(1, [2, -1]), throwsArgumentError);
    expect(() => split(1, [1], start: 1), throwsRangeError);
  });
}
