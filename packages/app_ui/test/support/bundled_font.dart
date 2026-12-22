import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the bundled font, so text has its real width.
///
/// Without it, tests draw every letter as a square. Those are wider than real letters, which would
/// report overflows that do not exist. Contrast tests want the squares: thin real letters are mostly
/// blurred edges, and Flutter's contrast check would measure those instead of the text colour.
Future<void> loadBundledFont() async {
  final loader = FontLoader('packages/app_ui/Plus Jakarta Sans');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final bytes = File('lib/assets/fonts/PlusJakartaSans-$weight.ttf')
        .readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}
