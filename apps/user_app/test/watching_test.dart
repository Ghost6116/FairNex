import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/watching.dart';

import 'support/memory_databases.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = MemoryDatabases().open('ana-id');
    addTearDown(database.close);
  });

  Future<void> addFriend(String id) => database
      .into(database.friends)
      .insert(FriendsCompanion.insert(id: id, userId: id));

  Future<void> addLost(String id) => database
      .into(database.lostChanges)
      .insert(LostChangesCompanion.insert(groupId: id, changes: 1));

  test('somebody who starts to listen later gets everything too', () async {
    final stream = database.watchTables({
      database.friends,
    }, database.friends.count().getSingle);
    final first = <int>[];
    final second = <int>[];
    addTearDown(stream.listen(first.add).cancel);
    await pumpEventQueue();
    addTearDown(stream.listen(second.add).cancel);
    await pumpEventQueue();

    expect(
      [first, second],
      [
        [0],
        [0],
      ],
    );

    await addFriend('ben');
    await pumpEventQueue();
    expect(
      [first, second],
      [
        [0, 1],
        [0, 1],
      ],
    );
  });

  test('a listener who pauses gets the newest state afterwards, and one who '
      'stops gets nothing more', () async {
    final seen = <int>[];
    final subscription = database
        .watchTables({database.friends}, database.friends.count().getSingle)
        .listen(seen.add);
    await pumpEventQueue();

    subscription.pause();
    await addFriend('ben');
    await pumpEventQueue();
    expect(seen, [0]);
    subscription.resume();
    await pumpEventQueue();
    expect(seen, [0, 1]);

    await subscription.cancel();
    await addFriend('cleo');
    await pumpEventQueue();
    expect(seen, [0, 1]);
  });

  test('an error of the question reaches the listener', () async {
    await expectLater(
      database.watchTables({
        database.friends,
      }, () async => throw StateError('broken')),
      emitsError(isStateError),
    );
  });

  test('two watchers of different tables do not hide changes from each '
      'other', () async {
    final friends = <int>[];
    final lost = <int>[];
    final subscriptions = [
      database
          .watchTables({database.friends}, database.friends.count().getSingle)
          .listen(friends.add),
      database
          .watchTables({
            database.lostChanges,
          }, database.lostChanges.count().getSingle)
          .listen(lost.add),
    ];
    await pumpEventQueue();

    await addFriend('ben');
    await pumpEventQueue();
    await addLost('trip');
    await pumpEventQueue();

    expect(friends, [0, 1]);
    expect(lost, [0, 1]);
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
  });
}
