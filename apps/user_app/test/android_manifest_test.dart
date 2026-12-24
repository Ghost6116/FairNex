import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Reads the Android files, because nothing in the app notices when one of these settings is lost.
void main() {
  const main = 'android/app/src/main';
  String read(String path) =>
      File(path)
          .readAsStringSync()
          .replaceAll(RegExp('<!--.*?-->', dotAll: true), '');

  final manifest = read('$main/AndroidManifest.xml');
  final application = RegExp('<application[^>]*>').stringMatch(manifest)!;

  test('the release app may use the internet', () {
    expect(
      manifest,
      contains('<uses-permission android:name="android.permission.INTERNET"/>'),
    );
  });

  test('the main manifest does not allow unencrypted traffic', () {
    expect(manifest, isNot(contains('usesCleartextTraffic="true"')));
  });

  test('Android makes no backup of the app', () {
    expect(application, contains('android:allowBackup="false"'));
    expect(application, contains('android:fullBackupContent="false"'));
    expect(
      application,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
  });

  group('the backup rules keep everything out of', () {
    final rules = read('$main/res/xml/data_extraction_rules.xml');

    for (final (name, start) in [
      ('cloud-backup', '<cloud-backup>'),
      ('device-transfer', '<device-transfer>'),
      ('cross-platform-transfer', '<cross-platform-transfer platform="ios">'),
    ]) {
      test(name, () {
        final section = RegExp(
          '$start(.*?)</$name>',
          dotAll: true,
        ).firstMatch(rules)?.group(1);
        expect(section, isNotNull, reason: '$name is missing');

        final excluded = RegExp(r'<exclude domain="(\w+)" path="\."/>')
            .allMatches(section!)
            .map((match) => match.group(1));
        // Every domain that Android knows.
        expect(
          excluded,
          unorderedEquals([
            'root',
            'file',
            'database',
            'sharedpref',
            'external',
            'device_root',
            'device_file',
            'device_database',
            'device_sharedpref',
          ]),
        );
        expect(section, isNot(contains('<include')));
      });
    }
  });
}
