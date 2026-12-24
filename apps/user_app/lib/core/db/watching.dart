import 'dart:async';

import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';

extension Watching on AppDatabase {
  /// What [read] returns, now and after every change in one of the [tables]. Everybody who listens gets both,
  /// however late they start.
  ///
  /// All queries of [read] see the same moment.
  Stream<T> watchTables<T>(
    Set<TableInfo<Table, Object?>> tables,
    Future<T> Function() read,
  ) {
    final names = [for (final table in tables) table.actualTableName]..sort();
    final changes = customSelect(
      // Drift shares one stream between equal queries. The names make this one different.
      'SELECT ?',
      variables: [Variable(names.join(' '))],
      readsFrom: tables,
    ).watch();
    // `asyncMap` alone would give a second listener nothing before the next change.
    return Stream.multi((listener) {
      final subscription = changes
          .asyncMap((_) => transaction(read))
          .listen(
            listener.addSync,
            onError: listener.addErrorSync,
            onDone: listener.closeSync,
          );
      listener
        ..onPause = subscription.pause
        ..onResume = subscription.resume
        ..onCancel = () => unawaited(subscription.cancel());
    });
  }
}
