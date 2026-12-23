import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Where [savePicture] writes to, for example
/// `USER_APP_PICTURES=D:/pictures flutter test test/welcome_pictures_test.dart`.
final String? _folder = Platform.environment['USER_APP_PICTURES'];

/// Makes tests look like the real app: loads its fonts, icons too, and hides the debug banner. Without the
/// fonts, tests draw each letter as a square.
///
/// This stays for all later tests of the same file.
Future<void> prepareForPictures() async {
  WidgetsApp.debugAllowBannerOverride = false;
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json'));
  for (final family in (manifest as List).cast<Map<String, Object?>>()) {
    final loader = FontLoader(family['family']! as String);
    for (final font
        in (family['fonts']! as List).cast<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(font['asset']! as String));
    }
    await loader.load();
  }
}

/// Saves what the app shows as `<name>.png`, with two pixels per logical pixel like the design pictures.
///
/// Writes nothing when the environment variable USER_APP_PICTURES names no folder.
Future<void> savePicture(WidgetTester tester, String name) async {
  final folder = _folder;
  if (folder == null) return;

  final view = tester.binding.renderViews.single;
  // The layer of the whole window, so nothing needs a RepaintBoundary.
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(
      Offset.zero & view.size * view.flutterView.devicePixelRatio,
      pixelRatio: 2 / view.flutterView.devicePixelRatio,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$folder/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}
