import 'package:app_ui/app_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/component_sizes.dart';

/// Browsers on Windows, macOS and Linux use Flutter's desktop defaults, which make buttons 8 px lower
/// unless the theme prevents it.
void main() {
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  final platform = AppTheme.light.platform; // builds the theme as Windows
  debugDefaultTargetPlatformOverride = null; // the test framework insists

  test('the theme was built as Windows', () {
    expect(platform, TargetPlatform.windows);
  });
  testComponentSizes();
}
