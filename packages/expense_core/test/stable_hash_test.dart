import 'dart:convert';
import 'dart:math';

import 'package:expense_core/src/stable_hash.dart';
import 'package:test/test.dart';

void main() {
  test('gives the published FNV-1a values', () {
    expect(stableHash(''), 0x811c9dc5);
    expect(stableHash('a'), 0xe40c292c);
    expect(stableHash('foobar'), 0xbf9cf968);
  });

  test('is exact in a browser too: 1,000 random texts against BigInt', () {
    final random = Random(20261223);
    for (var i = 0; i < 1000; i++) {
      // Up to U+07FF, so that some characters are more than one byte.
      final text = String.fromCharCodes([
        for (var n = random.nextInt(40); n > 0; n--) random.nextInt(0x800),
      ]);

      expect(stableHash(text), _hashWithBigInt(text), reason: '"$text"');
    }
  });
}

int _hashWithBigInt(String text) {
  var hash = BigInt.from(0x811c9dc5);
  for (final byte in utf8.encode(text)) {
    hash = ((hash ^ BigInt.from(byte)) * BigInt.from(0x01000193)).toUnsigned(
      32,
    );
  }
  return hash.toInt();
}
