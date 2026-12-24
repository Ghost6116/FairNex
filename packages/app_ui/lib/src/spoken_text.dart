/// [text] for screen readers. A soft hyphen only says where a long word may be divided, and some of them would
/// read it aloud.
String spoken(String text) => text.replaceAll('\u00AD', '');
