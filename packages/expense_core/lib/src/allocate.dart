/// Splits [total] in proportion to [weights] and adds up to it exactly (largest remainder).
///
/// Everyone gets their ideal part rounded down. The units left over go one each to the largest
/// cut-off fractions. Equal fractions are served in list order, beginning at index [start] and
/// going round. A weight of 0 always gets 0.
///
/// This is the only place where money is rounded. Throws an [ArgumentError] when [total] or a
/// weight is negative, when all weights are 0, or when [start] is not an index of [weights].
List<int> allocate(int total, List<BigInt> weights, {int start = 0}) {
  RangeError.checkNotNegative(total, 'total');
  RangeError.checkValidIndex(start, weights, 'start');
  final sum = weights.fold(BigInt.zero, (sum, weight) => sum + weight);
  if (sum == BigInt.zero || weights.any((weight) => weight.isNegative)) {
    throw ArgumentError.value(
      weights,
      'weights',
      'must be 0 or more, and not all 0',
    );
  }

  final parts = <int>[];
  final fractions = <BigInt>[];
  var left = total;
  for (final weight in weights) {
    final product = BigInt.from(total) * weight;
    final part = (product ~/ sum).toInt();
    parts.add(part);
    fractions.add(product % sum);
    left -= part;
  }
  if (left == 0) return parts;

  int turn(int index) => (index - start) % weights.length;
  final order = List.generate(weights.length, (index) => index)
    ..sort((a, b) {
      final byFraction = fractions[b].compareTo(fractions[a]);
      return byFraction != 0 ? byFraction : turn(a).compareTo(turn(b));
    });
  for (final index in order.take(left)) {
    parts[index]++;
  }
  return parts;
}
