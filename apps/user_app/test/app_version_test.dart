import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/config/app_version.dart';

void main() {
  test('the version on the Account page is the one in pubspec.yaml', () {
    final version = RegExp(
      r'^version: (\S+)\+\d+$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);

    expect(appVersion, version);
  });
}
