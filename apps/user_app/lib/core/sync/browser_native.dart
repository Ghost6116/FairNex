/// A phone has no tabs: only one app at a time uses its database.
Future<T> withTabLock<T>(String name, Future<T> Function() action) => action();

/// A phone app does not hear of a new connection. It notices with its next try.
void Function() whenBrowserIsOnline(void Function() action) => () {};
