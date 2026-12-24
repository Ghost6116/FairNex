import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/text_line.dart';

void main() {
  test('pasted text becomes one line', () {
    expect(cleanLine('  Ana\r\nBerg\tSilva \n'), 'Ana  Berg Silva');
    expect(cleanLine('An\u0000a\u0007'), 'Ana');
    expect(cleanLine('\u202eAna\u2069 12.00'), 'Ana 12.00');
    expect(cleanLine(' \u00a0\u3000\ufeff'), '');
  });

  test('other characters stay as they are', () {
    for (final text in const [
      'Änne 😀',
      '👨‍👩‍👧',
      'आंश कुमार',
      'أنا',
      '安',
      "O'Neil-Smith",
    ]) {
      expect(cleanLine(text), text);
    }
  });

  test('a line in which nobody sees anything is empty', () {
    for (final text in const [
      '\u200b',
      '\u200d\u200d',
      '\u00ad \u2060',
      '\u200e\u200f',
      // They have a width, but no shape.
      '\u3164',
      '\u2800',
      '\u115f\u1160',
      '\ufe0f',
    ]) {
      expect(cleanLine(text), '', reason: '${text.runes}');
    }
    // A Persian name with a joiner that belongs there.
    expect(cleanLine('علی\u200cرضا'), 'علی\u200cرضا');
  });

  test('half of an emoji goes', () {
    final emoji = '😀'.codeUnits;
    expect(cleanLine('A${String.fromCharCode(emoji.first)}na'), 'Ana');
    expect(cleanLine('Ana${String.fromCharCode(emoji.last)}'), 'Ana');
  });

  test('nothing is left that the server refuses, for any character', () {
    // What Postgres 17 counts as [[:cntrl:]] and \s, asked for every character on 2026-12-23.
    const refused = [
      (0x01, 0x1F),
      (0x7F, 0x9F),
      (0x2028, 0x202E),
      (0x2066, 0x2069),
    ];
    const spaces = [
      (0x09, 0x0D),
      (0x1C, 0x20),
      (0x85, 0x85),
      (0xA0, 0xA0),
      (0x1680, 0x1680), //
      (0x2000, 0x200A), (0x2028, 0x2029), (0x202F, 0x202F), (0x205F, 0x205F),
      (0x3000, 0x3000),
    ];
    bool isIn(List<(int, int)> ranges, int character) =>
        ranges.any((range) => character >= range.$1 && character <= range.$2);

    for (var character = 1; character <= 0x10FFFF; character++) {
      final text = String.fromCharCode(character);
      final left = cleanLine('${text}a${text}b$text').runes.toList();
      if (left.any((character) => isIn(refused, character)) ||
          isIn(spaces, left.first) ||
          isIn(spaces, left.last)) {
        fail('U+${character.toRadixString(16)}');
      }
    }
  });

  test('the length of a line counts characters like the server does', () {
    LineProblem? check(String typed) => lineProblemOf(typed, maxLength: 3);

    expect(check(''), LineProblem.empty);
    expect(check(' \n\u202e '), LineProblem.empty);
    expect(check(' abc\n'), isNull);
    expect(check('😀😀😀'), isNull);
    expect(check('abcd'), LineProblem.tooLong);
    expect(check('a\tbc'), LineProblem.tooLong);
  });
}
