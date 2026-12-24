/// Makes [text] fit for a line that everybody in a group sees, such as a name. The server refuses the
/// characters that this one removes (docs/DATA_MODEL.md).
///
/// Line breaks and tabs become spaces, so a pasted text keeps its words apart. Other control characters go,
/// and so do those that turn the direction of the text after them, for example of an amount.
///
/// A line in which nobody can see anything is empty. Next to other characters, the invisible ones stay: names
/// in some languages and some emoji need them.
String cleanLine(String text) {
  final line = String.fromCharCodes([
    for (final character in text.runes)
      if (_isBreak(character))
        0x20
      else if (!_isForbidden(character))
        character,
  ]).trim();
  return line.runes.every(_isInvisible) ? '' : line;
}

bool _isBreak(int character) =>
    character >= 0x09 && character <= 0x0D ||
    character == 0x85 ||
    character == 0x2028 ||
    character == 0x2029;

bool _isForbidden(int character) =>
    character < 0x20 ||
    character >= 0x7F && character <= 0x9F ||
    character >= 0x202A && character <= 0x202E ||
    character >= 0x2066 && character <= 0x2069 ||
    // Half of a pair, which is no character at all. JSON for the server cannot hold it.
    character >= 0xD800 && character <= 0xDFFF;

/// Spaces, and what Unicode calls "default ignorable" as far as a keyboard or a web page can bring it here:
/// joiners, soft hyphens, fillers of Korean syllables, the marks before an emoji. The empty Braille sign is not
/// on that list but looks the same.
bool _isInvisible(int character) =>
    String.fromCharCode(character).trim().isEmpty ||
    const {
      0x00AD,
      0x034F,
      0x061C,
      0x2800,
      0x3164,
      0xFFA0,
    }.contains(character) ||
    character >= 0x115F && character <= 0x1160 ||
    character >= 0x17B4 && character <= 0x17B5 ||
    character >= 0x180B && character <= 0x180F ||
    character >= 0x200B && character <= 0x200F ||
    character >= 0x2060 && character <= 0x206F ||
    character >= 0xFE00 && character <= 0xFE0F ||
    character >= 0xE0000 && character <= 0xE0FFF;

/// What is wrong with a typed line.
enum LineProblem { empty, tooLong }

/// Checks a [typed] line that can have [maxLength] characters, counted like the server does: an emoji is one or
/// more of them. Null means that [cleanLine] of it can be saved.
LineProblem? lineProblemOf(String typed, {required int maxLength}) {
  final length = cleanLine(typed).runes.length;
  if (length == 0) return LineProblem.empty;
  return length > maxLength ? LineProblem.tooLong : null;
}
