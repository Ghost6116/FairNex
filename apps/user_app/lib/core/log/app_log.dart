import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Writes [text] to the console, with an error [code] and the place in the code if there are any.
///
/// It takes no error object on purpose: the text of a database error contains the real values, such
/// as emails and amounts. Never put data into [code] either.
void logProblem(
  @mustBeConst String text, {
  String? code,
  StackTrace? stackTrace,
}) {
  debugPrint(
    [
      if (code == null) text else '$text [$code]',
      if (stackTrace != null)
        ...LineSplitter.split('$stackTrace').where(_place.hasMatch),
    ].join('\n'),
  );
}

/// Runs [start] and logs every error that nothing catches, without its message.
///
/// Flutter's own output contains the message.
void runWithErrorLog(void Function() start) {
  // An error while drawing can come back with every frame. The place is written once per type of error:
  // the console is slow, and what waits for it would fill the memory.
  final seen = <Type>{};
  void logUncaught(Object error, StackTrace? stackTrace) => logProblem(
    'Uncaught error',
    code: '${error.runtimeType}',
    stackTrace: seen.add(error.runtimeType) ? stackTrace : null,
  );

  FlutterError.onError = (details) =>
      logUncaught(details.exception, details.stack);
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    logUncaught(error, stackTrace);
    return true;
  };
  // Flutter web never calls PlatformDispatcher.onError (flutter/flutter issue 100277).
  runZonedGuarded(start, logUncaught);
}

/// A line of a stack trace that names a place in the code.
///
/// Other lines are left out: in a browser, a stack trace starts with the message of the error.
final _place = RegExp(
  r'^#\d+ .+ \((?:package|dart|file):\S+\)$' // Android and iOS
  r'|^\s+at (?:.+ \()?https?://\S+:\d+:\d+\)?$' // Chrome and Edge
  r'|^[^\s@]*@https?://\S+:\d+:\d+$', // Firefox and Safari
);
