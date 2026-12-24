/// [text] in the form that a search compares: lower case, without accents and punctuation, one space
/// between the words. Signs of currencies stay, because people search for them.
String searchable(String text) => text
    .toLowerCase()
    // Marks that stand alone, and apostrophes: "Paʻanga" is found as "paanga".
    .replaceAll(RegExp(r"[\p{M}\p{Lm}'’]", unicode: true), '')
    .replaceAllMapped(_accented, (match) => _plain[match[0]]!)
    .replaceAll(RegExp(r'[^\p{L}\p{N}\p{Sc}]+', unicode: true), ' ')
    .trim();

/// The [items] that contain every word of [query], in their order. Those in which a word starts with the
/// first word of [query] come first: "us" should find the US dollar before the Australian one.
///
/// [textOf] returns the words of an item, already [searchable].
List<T> search<T>(
  List<T> items,
  String query, {
  required String Function(T item) textOf,
}) {
  final words = searchable(query).split(' ');
  final starts = <T>[];
  final others = <T>[];
  for (final item in items) {
    final text = textOf(item);
    if (!words.every(text.contains)) continue;
    (' $text'.contains(' ${words.first}') ? starts : others).add(item);
  }
  return [...starts, ...others];
}

const _letters = {
  'a': 'àáâãäåāăąǎạảấầẩẫậắằẳẵặ',
  'ae': 'æ',
  'c': 'çćĉċč',
  'd': 'ďđð',
  'e': 'èéêëēĕėęěẹẻẽếềểễệ',
  'g': 'ĝğġģ',
  'h': 'ĥħ',
  'i': 'ìíîïĩīĭįıỉị',
  'j': 'ĵ',
  'k': 'ķ',
  'l': 'ĺļľŀł',
  'n': 'ñńņňŉ',
  'o': 'òóôõöøōŏőơọỏốồổỗộớờởỡợ',
  'oe': 'œ',
  'r': 'ŕŗř',
  's': 'śŝşšș',
  'ss': 'ß',
  't': 'ţťŧț',
  'th': 'þ',
  'u': 'ùúûüũūŭůűųưụủứừửữự',
  'w': 'ŵ',
  'y': 'ýÿŷỳỵỷỹ',
  'z': 'źżž',
};

final Map<String, String> _plain = {
  for (final MapEntry(key: plain, value: accented) in _letters.entries)
    for (final letter in accented.split('')) letter: plain,
};

final _accented = RegExp('[${_letters.values.join()}]');
