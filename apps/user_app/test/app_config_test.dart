import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/config/app_config.dart';

void main() {
  void check(String url, {required bool isRelease}) =>
      checkSupabaseUrl(url, isRelease: isRelease);

  group('a release build', () {
    for (final url in [
      'https://abc.supabase.co',
      // CI builds the web app with this one.
      'http://localhost:54321',
      'http://127.0.0.1:54321',
    ]) {
      test('accepts $url', () => check(url, isRelease: true));
    }

    for (final url in [
      '',
      'http://example.com',
      'http://10.0.2.2:54321',
      'http://localhost.example.com',
      'http://127.0.0.1.example.com',
      'http://localhost@example.com',
      'https://',
      'localhost:54321',
      'abc.supabase.co',
      'ftp://localhost',
      'https://abc.supabase.co ',
      'https://abc.supabase.co/\n',
    ]) {
      test('refuses "${url.replaceAll('\n', r'\n')}"', () {
        expect(() => check(url, isRelease: true), throwsStateError);
      });
    }
  });

  group('a debug or profile build', () {
    for (final url in [
      '', // The app shell runs without a backend.
      'http://10.0.2.2:54321',
      'http://192.168.0.10:54321',
      'https://abc.supabase.co',
    ]) {
      test('accepts "$url"', () => check(url, isRelease: false));
    }

    test('refuses something that is no address', () {
      expect(
        () => check('abc.supabase.co', isRelease: false),
        throwsStateError,
      );
    });
  });

  test('the error names the setting but not its value', () {
    // Address and key are easy to mix up.
    const key = 'sb_publishable_made_up';

    expect(
      () => check(key, isRelease: true),
      throwsA(
        isA<StateError>().having(
          (error) => '$error',
          'text',
          allOf(contains('SUPABASE_URL'), isNot(contains(key))),
        ),
      ),
    );
  });
}
