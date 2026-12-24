/// Makes [text] fit for a line that everybody in a group sees, such as a name. The server refuses the
/// characters that this one removes (docs/DATA_MODEL.md).
///
/// Line breaks and tabs become spaces, so a pasted text keeps its words apart. Other control characters go,
/// and so do those that turn the direction of the text after them, for example of an amount.
String cleanLine(String text) => String.fromCharCodes([
  for (final character in text.runes)
    if (_isBreak(character)) 0x20 else if (!_isForbidden(character)) character,
]).trim();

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

/// What is wrong with a typed line.
enum LineProblem { empty, tooLong }

/// Checks a [typed] line that can have [maxLength] characters, counted like the server does: an emoji is one or
/// more of them. Null means that [cleanLine] of it can be saved.
LineProblem? lineProblemOf(String typed, {required int maxLength}) {
  final length = cleanLine(typed).runes.length;
  if (length == 0) return LineProblem.empty;
  return length > maxLength ? LineProblem.tooLong : null;
}
