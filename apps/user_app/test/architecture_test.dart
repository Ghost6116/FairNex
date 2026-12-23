import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The packages that come with supabase_flutter, and itself.
final _supabaseImport = RegExp(
  r'''^\s*(?:import|export)\s+['"]package:'''
  '(?:supabase|gotrue|postgrest|realtime_client|storage_client|functions_client)',
  multiLine: true,
);

/// A class that draws something, for example `extends ConsumerWidget`.
final _widget = RegExp(r'\bextends\s+(?:\w*Widget|\w*State<\w+>)');

const _allowedFolders = [
  'lib/core/backend/',
  'lib/core/sync/',
  'lib/features/auth/data/',
];

/// Says what is wrong with the file at [path], or null.
String? _problemOf(String path, String source) {
  if (!_supabaseImport.hasMatch(source)) return null;
  if (!_allowedFolders.any(path.startsWith)) {
    return '$path imports Supabase. Only ${_allowedFolders.join(', ')} may';
  }
  if (path.contains('/presentation/') || _widget.hasMatch(source)) {
    return '$path has a widget and imports Supabase';
  }
  return null;
}

void main() {
  test('only the sign-in and the sync talk to Supabase, never a widget', () {
    final sources = {
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          file.path.replaceAll(r'\', '/'): file.readAsStringSync(),
    };
    // Otherwise the search itself does not work.
    expect(sources.values.where(_supabaseImport.hasMatch), isNotEmpty);

    expect([
      for (final MapEntry(key: path, value: source) in sources.entries)
        ?_problemOf(path, source),
    ], isEmpty);
  });

  test('the check finds what it is there for', () {
    const import = "import 'package:supabase_flutter/supabase_flutter.dart';\n";
    const widget = 'class Page extends ConsumerWidget {}';

    for (final (path, source) in [
      ('lib/main.dart', import),
      ('lib/features/groups/data/groups.dart', import),
      ('lib/features/auth/presentation/code_screen.dart', import),
      (
        'lib/features/auth/domain/a.dart',
        "export 'package:gotrue/gotrue.dart';",
      ),
      (
        'lib/features/groups/a.dart',
        'import "package:postgrest/postgrest.dart";',
      ),
      ('lib/core/backend/page.dart', '$import$widget'),
      (
        'lib/core/sync/page.dart',
        '${import}class _PageState extends State<Page> {}',
      ),
    ]) {
      expect(_problemOf(path, source), isNotNull, reason: '$path: $source');
    }

    expect(_problemOf('lib/core/sync/engine.dart', import), isNull);
    expect(_problemOf('lib/features/groups/page.dart', widget), isNull);
  });

  test('no package loads a script from Google at the start', () {
    final lockFile = File('../../pubspec.lock').readAsStringSync();

    expect(lockFile, contains('supabase_flutter:'));
    expect(lockFile, isNot(contains('google_sign_in')));
  });
}
