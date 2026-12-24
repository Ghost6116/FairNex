import 'dart:io';

import 'package:app_ui/app_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reads the files that a browser shows before Flutter draws anything.
void main() {
  final page = File('web/index.html').readAsStringSync();
  final script = File('web/flutter_bootstrap.js').readAsStringSync();

  String colorOf(AppColors colors) {
    final rgb = colors.canvas.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  test('the page has the colours of the app while it loads', () {
    expect(
      page,
      contains('    body { background: ${colorOf(AppColors.light)}; }'),
    );
    expect(
      page,
      contains(
        '@media (prefers-color-scheme: dark) '
        '{ body { background: ${colorOf(AppColors.dark)}; } }',
      ),
    );
  });

  test('it shows the logo until the first frame of Flutter', () {
    final shapes = RegExp('<(?:rect|path) .*>');
    final logo = File('../landing/favicon.svg').readAsStringSync();
    expect(
      shapes.allMatches(page).map((m) => m[0]),
      shapes.allMatches(logo).map((m) => m[0]),
    );
    expect(page, contains('<svg id="loading" '));
    expect(
      script,
      contains(
        "addEventListener('flutter-first-frame', "
        "() => document.getElementById('loading').remove())",
      ),
    );
  });

  test('an address with two slashes at the start is put right before Flutter '
      'reads it', () {
    final repair = script.indexOf(
      "history.replaceState(null, '', "
      r"location.pathname.replace(/^\/+/, '/') + location.search);",
    );
    expect(repair, isNonNegative);
    expect(repair, lessThan(script.indexOf('_flutter.loader.load()')));
  });

  test('no script stands in the page: the script rules allow only files', () {
    expect(
      RegExp(
        '<script.*?</script>',
        dotAll: true,
      ).allMatches(page).map((m) => m[0]),
      ['<script src="flutter_bootstrap.js" async></script>'],
    );
  });
}
