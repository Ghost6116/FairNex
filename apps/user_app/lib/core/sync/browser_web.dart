import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart';

/// How long a tab waits for the others.
const _waitLimit = Duration(seconds: 30);

/// Runs [action] while no other tab of this browser runs one with the same [name].
///
/// It is a lock of the browser, which also releases it when a tab is closed. When another tab holds it for
/// too long, [action] runs all the same: nothing breaks then, the tabs only do the same work twice.
Future<T> withTabLock<T>(String name, Future<T> Function() action) async {
  final navigator = window.navigator;
  // Only pages from https or from this computer have locks.
  if (!navigator.has('locks')) return action();

  final isMyTurn = Completer<void>();
  final isDone = Completer<void>();
  final waiting = AbortController();
  final timer = Timer(_waitLimit, () => waiting.abort());

  JSPromise<JSAny?> onGranted(Lock? _) {
    timer.cancel();
    isMyTurn.complete();
    return isDone.future.toJS;
  }

  void goOnWithout(Object _) {
    timer.cancel();
    if (!isMyTurn.isCompleted) isMyTurn.complete();
  }

  final request = navigator.locks.request(
    name,
    LockOptions(signal: waiting.signal),
    onGranted.toJS,
  );
  unawaited(request.toDart.then((_) {}, onError: goOnWithout));
  await isMyTurn.future;
  try {
    return await action();
  } finally {
    isDone.complete();
  }
}

/// Calls [action] every time the browser gets a connection. Call the result to stop that.
void Function() whenBrowserIsOnline(void Function() action) {
  final listener = ((Event _) => action()).toJS;
  window.addEventListener('online', listener);
  return () => window.removeEventListener('online', listener);
}
