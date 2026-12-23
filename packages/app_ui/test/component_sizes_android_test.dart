import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/component_sizes.dart';

void main() {
  test('runs as Android', () {
    expect(defaultTargetPlatform, TargetPlatform.android);
  });
  testComponentSizes();
}
