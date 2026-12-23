import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/main.dart' as app;

/// Runs the app's own main() at [url] in a window of [size] logical pixels.
Future<void> openApp(
  WidgetTester tester, {
  String url = '/',
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher
    ..defaultRouteNameTestValue = url
    ..localesTestValue = [locale]
    ..textScaleFactorTestValue = textScale
    ..platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  app.main();
  await tester.pumpAndSettle();
}
