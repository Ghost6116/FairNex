import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/log/app_log.dart';

/// Its text holds real values, like the text of an SqliteException or a PostgrestException.
class _DatabaseError implements Exception {
  @override
  String toString() =>
      'Key (email)=(mara@example.com) already exists\nparameters: 4711.50, Mara';
}

void main() {
  /// Runs [body] and returns everything that reaches the console.
  Future<String> consoleOf(void Function() body) async {
    final lines = <String>[];
    runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => lines.add(line),
      ),
    );
    await pumpEventQueue();
    return lines.join('\n');
  }

  void expectNoPersonalData(String console) {
    expect(console, isNot(contains('mara@example.com')));
    expect(console, isNot(contains('4711')));
    expect(console, isNot(contains('Mara')));
  }

  setUp(() {
    final debugPrintBefore = debugPrint;
    final flutterBefore = FlutterError.onError;
    final platformBefore = PlatformDispatcher.instance.onError;
    // The normal one holds long texts back for a second.
    debugPrint = debugPrintSynchronously;
    addTearDown(() {
      debugPrint = debugPrintBefore;
      FlutterError.onError = flutterBefore;
      PlatformDispatcher.instance.onError = platformBefore;
    });
  });

  test('writes the text, the code and the place', () async {
    final console = await consoleOf(
      () => logProblem(
        'Saving failed',
        code: '23505',
        stackTrace: StackTrace.current,
      ),
    );

    expect(console, startsWith('Saving failed [23505]\n#0 '));
    expect(console, contains('app_log_test.dart'));
  });

  test('writes only the text when there is nothing else', () async {
    expect(await consoleOf(() => logProblem('No connection')), 'No connection');
  });

  // In a browser the text of a stack trace starts with the message of the error.
  for (final (name, frame) in [
    ('Android', '#1      save (package:user_app/main.dart:12)'),
    ('Chrome', '    at Object.save (http://localhost:3000/main.dart.js:1:23)'),
    ('Chrome', '    at https://app.example.com/main.dart.js:1:23'),
    ('Safari', 'save@https://app.example.com/main.dart.js:1:23'),
  ]) {
    test('keeps only the places of a stack trace: $name, $frame', () async {
      final console = await consoleOf(
        () => logProblem(
          'Saving failed',
          stackTrace: StackTrace.fromString('${_DatabaseError()}\n$frame\n'),
        ),
      );

      expect(console, 'Saving failed\n$frame');
    });
  }

  group(
    'an error that nothing catches is logged without its message, from',
    () {
      for (final (name, fail) in <(String, void Function())>[
        (
          'Flutter',
          () => FlutterError.reportError(
            FlutterErrorDetails(
              exception: _DatabaseError(),
              stack: StackTrace.current,
            ),
          ),
        ),
        (
          'the platform',
          () => PlatformDispatcher.instance.onError!(
            _DatabaseError(),
            StackTrace.current,
          ),
        ),
        ('a future', () => unawaited(Future(() => throw _DatabaseError()))),
        ('the start itself', () => throw _DatabaseError()),
      ]) {
        test(name, () async {
          final console = await consoleOf(() => runWithErrorLog(fail));

          expectNoPersonalData(console);
          expect(console, startsWith('Uncaught error [_DatabaseError]\n#0 '));
          expect(console, contains('app_log_test.dart'));
        });
      }
    },
  );

  test(
    'an error that comes back with every frame shows its place once',
    () async {
      final details = FlutterErrorDetails(
        exception: _DatabaseError(),
        stack: StackTrace.current,
      );

      final console = await consoleOf(
        () => runWithErrorLog(() {
          for (var frame = 0; frame < 3; frame++) {
            FlutterError.reportError(details);
          }
        }),
      );

      expect('Uncaught error'.allMatches(console), hasLength(3));
      expect('#0 '.allMatches(console), hasLength(1));
    },
  );

  test('nothing else in the app writes to the console', () {
    final comment = RegExp('//.*');
    final output = RegExp(r'\b(print|debugPrint\w*)\b|dart:developer');

    final files = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          if (output.hasMatch(file.readAsStringSync().replaceAll(comment, '')))
            file.path.replaceAll(r'\', '/'),
    ];

    expect(files, ['lib/core/log/app_log.dart']);
  });
}
