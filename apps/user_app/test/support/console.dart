import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs [body] and returns everything that reaches the console meanwhile.
Future<String> consoleOf(FutureOr<void> Function() body) async {
  // The normal one holds long texts back for a second.
  final debugPrintBefore = debugPrint;
  debugPrint = debugPrintSynchronously;
  addTearDown(() => debugPrint = debugPrintBefore);

  final lines = <String>[];
  await runZoned(
    () async => body(),
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) => lines.add(line),
    ),
  );
  await pumpEventQueue();
  return lines.join('\n');
}
