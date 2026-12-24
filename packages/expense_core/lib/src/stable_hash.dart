import 'dart:convert';

/// The 32-bit FNV-1a hash of [text] as UTF-8: 0 to 4294967295, the same on every device.
///
/// `String.hashCode` differs between a phone and a browser, so it must never decide who pays a
/// leftover cent.
int stableHash(String text) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(text)) {
    final mixed = hash ^ byte;
    // This is mixed * 0x01000193, the FNV prime, modulo 2^32. Multiplied at once the product can
    // pass 2^53, where a browser rounds it. Only the lowest byte survives a multiplication by 2^24.
    hash = (mixed * 0x193 + (mixed & 0xff) * 0x1000000) % 0x100000000;
  }
  return hash;
}
