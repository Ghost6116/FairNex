import 'dart:convert';
import 'dart:io';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Compares the icons with the list that comes with the font. A wrong number shows another icon, or
/// none, and no other test would notice.
void main() {
  final lucide = jsonDecode(
    File('test/support/lucide_codepoints.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final codePoints = (lucide['codepoints']! as Map).cast<String, int>();
  final source = File('lib/src/app_icons.dart').readAsStringSync();

  test('every icon has the code point of the Lucide icon it names', () {
    final icons = RegExp(
      r'Lucide\s+(?:/// )?`([a-z0-9-]+)`\.\n'
      r'  static const IconData (\w+) = IconData\(\s*0x([0-9a-f]+),\s*'
      r'fontFamily: _family,\s*fontPackage: _package,',
    ).allMatches(source).toList();

    expect(
      icons,
      hasLength('IconData('.allMatches(source).length),
      reason: 'an icon without a Lucide name, or not const',
    );
    for (final icon in icons) {
      expect(
        int.parse(icon[3]!, radix: 16),
        codePoints[icon[1]],
        reason: '${icon[2]} is not the icon ${icon[1]}',
      );
    }
    expect({for (final icon in icons) icon[1]}, codePoints.keys.toSet());
  });

  test('the font is the one the list was copied from', () {
    expect(
      File('lib/assets/fonts/Lucide.ttf').lengthSync(),
      lucide['fontBytes'],
    );
  });

  testWidgets('the package bundles the font under the name the icons use', (
    tester,
  ) async {
    final manifest = await tester.runAsync(
      () => rootBundle.loadString('FontManifest.json'),
    );

    expect(manifest, contains('"family":"${AppIcons.add.fontFamily}"'));
    expect(AppIcons.add.fontPackage, 'app_ui');
  });

  test('arrows turn around in languages that are read from the right', () {
    for (final icon in [
      AppIcons.back,
      AppIcons.forward,
      AppIcons.chevronRight,
    ]) {
      expect(icon.matchTextDirection, isTrue);
    }
  });
}
