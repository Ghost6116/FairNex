import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/ids.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/features/groups/data/group_repository.dart';
import 'package:user_app/features/groups/domain/group.dart';
import 'package:user_app/features/groups/domain/group_type.dart';
import 'package:uuid/uuid.dart';

import 'support/memory_databases.dart';

const ana = 'a11a0000-0000-4000-8000-000000000001';
const ben = 'b0b00000-0000-4000-8000-000000000002';

void main() {
  late AppDatabase database;
  late GroupRepository groups;

  setUp(() async {
    database = MemoryDatabases().open(ana);
    addTearDown(database.close);
    groups = GroupRepository(database, ana);
    await database
        .into(database.profiles)
        .insert(
          ProfilesCompanion.insert(id: ana, displayName: const Value('Ana')),
        );
    await database
        .into(database.friends)
        .insert(
          FriendsCompanion.insert(
            id: 'friendship',
            userId: ben,
            name: const Value('Ben'),
            avatarPath: const Value('ben.jpg'),
          ),
        );
  });

  Future<String> newGroup({
    String name = 'Lisbon',
    Set<String> friendIds = const {},
    List<String> placeholders = const [],
  }) => groups.create(
    name: name,
    type: GroupType.trip,
    currency: 'EUR',
    friendIds: friendIds,
    placeholders: placeholders,
  );

  Future<GroupDetails> read(String id) async => (await groups.watch(id).first)!;

  Future<int> changeCount() => database.outbox.count().getSingle();

  /// The server has everything.
  Future<void> markSaved() async {
    await database.delete(database.outbox).go();
    await database
        .update(database.groups)
        .write(const GroupsCompanion(rev: Value(1)));
    await database
        .update(database.groupMembers)
        .write(const GroupMembersCompanion(rev: Value(1)));
  }

  Matcher failsWith(GroupProblem problem) => throwsA(
    isA<GroupException>().having((error) => error.problem, 'problem', problem),
  );

  group('a new group', () {
    test('has everything that was typed, and can be used at once', () async {
      final id = await groups.create(
        name: '  Lisbon\nTrip ',
        type: GroupType.home,
        currency: 'INR',
        simplifyDebts: true,
        friendIds: {ben},
        placeholders: [' Tom '],
      );

      expect(Uuid.isValidUUID(fromString: id), isTrue);
      expect(id[14], '4', reason: 'The server takes only random ids');
      final details = await read(id);
      expect(
        details.group,
        Group(
          id: id,
          name: 'Lisbon Trip',
          type: GroupType.home,
          currency: 'INR',
          simplifyDebts: true,
          isNew: true,
          isComplete: true,
          waiting: 3,
          rejected: const [],
        ),
      );
      final [me, friend, tom] = details.members;
      expect(
        me,
        GroupMember(
          id: memberIdOf(groupId: id, userId: ana),
          userId: ana,
          name: 'Ana',
          avatarPath: null,
          isMe: true,
          isOwner: true,
          hasLeft: false,
          isWaiting: false,
          rejected: null,
        ),
      );
      expect(
        friend,
        GroupMember(
          id: memberIdOf(groupId: id, userId: ben),
          userId: ben,
          name: 'Ben',
          avatarPath: 'ben.jpg',
          isMe: false,
          isOwner: false,
          hasLeft: false,
          isWaiting: true,
          rejected: null,
        ),
      );
      expect((tom.name, tom.isPlaceholder, tom.isMe), ('Tom', true, false));
      expect(tom.id[14], '4');
    });

    test('has the member ids that the contract names', () {
      expect(
        memberIdOf(
          groupId: '60000000-0000-4000-8000-000000000003',
          userId: ana.toUpperCase(),
        ),
        'd5089821-ec6e-5ec3-a97c-3512e2c1324b',
      );
    });

    test('is saved as a whole or not at all', () async {
      await expectLater(
        newGroup(friendIds: {ben, 'a-stranger'}),
        failsWith(GroupProblem.notAFriend),
      );
      await expectLater(
        newGroup(placeholders: ['Tom', ' ']),
        throwsArgumentError,
      );

      expect(await groups.watchAll().first, isEmpty);
      expect(await database.groupMembers.count().getSingle(), 0);
      expect(await changeCount(), 0);
    });

    test('is refused with values that the server would refuse', () async {
      for (final name in ['', ' \n', 'x' * 81, '😀' * 81]) {
        await expectLater(newGroup(name: name), throwsArgumentError);
      }
      await expectLater(
        groups.create(name: 'A', type: GroupType.direct, currency: 'EUR'),
        throwsArgumentError,
      );
      for (final currency in ['', 'eur', 'XYZ']) {
        await expectLater(
          groups.create(name: 'A', type: GroupType.trip, currency: currency),
          throwsArgumentError,
        );
      }
      await newGroup(name: '😀' * 80);
    });
  });

  group('an edit', () {
    test('notes only what is different', () async {
      final id = await newGroup();
      await markSaved();

      await groups.edit(
        id,
        name: 'Lisbon ',
        type: GroupType.home,
        simplifyDebts: false,
      );

      final change = await database.select(database.outbox).getSingle();
      expect(change.fields, {'type': 'home'});
      expect((await read(id)).group.type, GroupType.home);
    });

    test('of nothing changes nothing', () async {
      final id = await newGroup();
      await markSaved();

      await groups.edit(id);
      await groups.edit(id, name: 'Lisbon', type: GroupType.trip);

      expect(await changeCount(), 0);
    });

    test('back to the old value goes out as long as the other one '
        'waits', () async {
      final id = await newGroup();
      await markSaved();
      await groups.edit(id, name: 'Porto');

      await groups.edit(id, name: 'Lisbon');

      final change = await database.select(database.outbox).getSingle();
      expect(change.fields, {'name': 'Lisbon'});
    });

    test('that was rejected goes out again when it is saved again', () async {
      final id = await newGroup();
      await markSaved();
      await groups.edit(id, name: 'Porto');
      await database
          .update(database.outbox)
          .write(const OutboxCompanion(state: Value(OutboxState.rejected)));

      await groups.edit(id, name: 'Porto');

      final change = await database.select(database.outbox).getSingle();
      expect(change.state, OutboxState.waiting);
      expect(change.fields, {'name': 'Porto'});
    });

    test('of the currency is possible only while the group is new', () async {
      final id = await newGroup();

      expect(await groups.changeCurrencyOfNew(id, 'JPY'), isTrue);
      expect((await read(id)).group.currency, 'JPY');
      await markSaved();
      expect(await groups.changeCurrencyOfNew(id, 'USD'), isFalse);

      expect((await read(id)).group.currency, 'JPY');
      expect(await changeCount(), 0);
      expect(() => groups.changeCurrencyOfNew(id, 'XYZ'), throwsArgumentError);
    });

    test('of a group that is gone says so', () async {
      for (final action in [
        () => groups.edit('gone', name: 'Porto'),
        () => groups.changeCurrencyOfNew('gone', 'USD'),
        () => groups.addFriend('gone', ben),
        () => groups.addPlaceholder('gone', 'Tom'),
        () => groups.renamePlaceholder('gone', 'Tom'),
      ]) {
        await expectLater(action(), failsWith(GroupProblem.gone));
      }
      expect(await groups.watch('gone').first, isNull);
    });

    test('of a hidden group is not possible', () async {
      final id = await newGroup();
      await markSaved();
      await database
          .update(database.groups)
          .write(
            const GroupsCompanion(
              type: Value(GroupType.direct),
              name: Value(null),
            ),
          );

      await expectLater(groups.edit(id, name: 'Us'), throwsArgumentError);
      await expectLater(groups.addFriend(id, ben), throwsArgumentError);
      await expectLater(groups.addPlaceholder(id, 'Tom'), throwsArgumentError);
      expect((await read(id)).group.name, isNull);
      expect(await groups.watchAll().first, isEmpty);
      expect(await changeCount(), 0);
    });
  });

  group('members', () {
    test('a friend who is there already changes nothing', () async {
      final id = await newGroup(friendIds: {ben});
      await markSaved();

      expect(
        await groups.addFriend(id, ben),
        memberIdOf(groupId: id, userId: ben),
      );

      expect(await changeCount(), 0);
    });

    test('a friend who has left is added again', () async {
      final id = await newGroup(friendIds: {ben});
      await markSaved();
      final member = memberIdOf(groupId: id, userId: ben);
      await (database.update(
        database.groupMembers,
      )..where((row) => row.id.equals(member))).write(
        const GroupMembersCompanion(hasLeft: Value(true), name: Value('Benny')),
      );
      expect((await read(id)).members.last.hasLeft, isTrue);

      await groups.addFriend(id, ben);

      final again = (await read(id)).members.last;
      expect(
        (again.name, again.hasLeft, again.isWaiting),
        ('Ben', false, true),
      );
      // The device still knows that the server has the row.
      final row = await (database.select(
        database.groupMembers,
      )..where((row) => row.id.equals(member))).getSingle();
      expect(row.rev, 1);
    });

    test('a placeholder gets a new name, and comes back with it', () async {
      final id = await newGroup(placeholders: ['Tom']);
      await markSaved();
      final tom = (await read(id)).members.last.id;

      await groups.renamePlaceholder(tom, 'Tom');
      expect(await changeCount(), 0);
      await groups.renamePlaceholder(tom, ' Tommy ');
      expect((await read(id)).members.last.name, 'Tommy');
      expect(await changeCount(), 1);

      await markSaved();
      await (database.update(database.groupMembers)
            ..where((row) => row.id.equals(tom)))
          .write(const GroupMembersCompanion(hasLeft: Value(true)));
      await groups.renamePlaceholder(tom, 'Tommy');
      expect((await read(id)).members.last.hasLeft, isFalse);
      expect(await changeCount(), 1);
    });

    test('a person with an account has their own name', () async {
      final id = await newGroup(friendIds: {ben});

      await expectLater(
        groups.renamePlaceholder(memberIdOf(groupId: id, userId: ben), 'B'),
        throwsArgumentError,
      );
      for (final name in ['', 'x' * 51]) {
        expect(() => groups.addPlaceholder(id, name), throwsArgumentError);
      }
    });

    test('100 people are the most, without those who left', () async {
      final id = await newGroup(
        placeholders: [for (var i = 1; i < 100; i++) 'Tom $i'],
      );
      await markSaved();
      final last = (await read(id)).members.last.id;
      Future<void> removeLast() =>
          (database.update(database.groupMembers)
                ..where((row) => row.id.equals(last)))
              .write(const GroupMembersCompanion(hasLeft: Value(true)));

      await expectLater(
        groups.addPlaceholder(id, 'One more'),
        failsWith(GroupProblem.full),
      );
      await expectLater(
        groups.addFriend(id, ben),
        failsWith(GroupProblem.full),
      );
      // Somebody who is there takes no new place, but somebody who comes back does.
      await groups.renamePlaceholder(last, 'Tommy');
      await removeLast();
      await groups.addFriend(id, ben);
      await expectLater(
        groups.renamePlaceholder(last, 'Back'),
        failsWith(GroupProblem.full),
      );

      expect(await changeCount(), 2);
      expect((await read(id)).members, hasLength(101));
    });

    test('500 people are the most, with those who left', () async {
      final id = await newGroup(placeholders: ['Tom']);
      final tom = (await read(id)).members.last.id;
      await database.batch(
        (batch) => batch.insertAll(database.groupMembers, [
          for (var i = 2; i < 500; i++)
            GroupMembersCompanion.insert(
              id: 'gone-$i',
              groupId: id,
              name: const Value('Gone'),
              hasLeft: const Value(true),
            ),
        ]),
      );
      await (database.update(database.groupMembers)
            ..where((row) => row.id.equals(tom)))
          .write(const GroupMembersCompanion(hasLeft: Value(true)));

      await expectLater(
        groups.addPlaceholder(id, 'One more'),
        failsWith(GroupProblem.full),
      );
      // Whoever was there once can still come back.
      await groups.renamePlaceholder(tom, 'Tom');

      expect((await read(id)).members, hasLength(500));
    });

    test('are in a fixed order: me, the others by name, those who '
        'left', () async {
      final id = await newGroup(
        friendIds: {ben},
        placeholders: ['zoe', 'Adam', 'Aaron', 'Adam'],
      );
      final adam = (await read(id)).members[1].id;
      await (database.update(database.groupMembers)
            ..where((row) => row.id.equals(adam)))
          .write(const GroupMembersCompanion(hasLeft: Value(true)));

      final members = (await read(id)).members;

      expect(
        [for (final member in members) member.name],
        ['Ana', 'Adam', 'Adam', 'Ben', 'zoe', 'Aaron'],
      );
      expect(members[1].id.compareTo(members[2].id), isNegative);
    });
  });

  group('watching', () {
    test('the list has the newest group first, with its people and '
        'changes', () async {
      final first = await newGroup(
        name: 'First',
        friendIds: {ben},
        placeholders: ['Gone'],
      );
      await markSaved();
      await (database.update(database.groupMembers)
            ..where((row) => row.name.equals('Gone')))
          .write(const GroupMembersCompanion(hasLeft: Value(true)));
      await database
          .update(database.groups)
          .write(GroupsCompanion(createdAt: Value(DateTime.utc(2026))));
      final second = await newGroup(name: 'Second', placeholders: ['Tom']);
      await (database.update(
        database.outbox,
      )..where((row) => row.kind.equalsValue(OutboxKind.member))).write(
        const OutboxCompanion(
          state: Value(OutboxState.rejected),
          lastError: Value('group_full'),
        ),
      );

      final [newer, older] = await groups.watchAll().first;

      expect((newer.group.id, newer.memberCount), (second, 2));
      expect(newer.group.waiting, 1);
      expect(newer.group.rejected.single.error, 'group_full');
      expect((older.group.id, older.memberCount), (first, 2));
      expect((older.group.waiting, older.group.isNew), (0, false));
    });

    test('sees every change, and only real ones', () async {
      final id = await newGroup();
      final list = <int>[];
      final names = <String?>[];
      final subscriptions = [
        groups.watchAll().listen((all) => list.add(all.length)),
        groups.watch(id).listen((details) => names.add(details?.group.name)),
      ];
      await pumpEventQueue();

      await groups.edit(id, name: 'Porto');
      await pumpEventQueue();
      // Something that nobody sees.
      await database
          .update(database.groups)
          .write(const GroupsCompanion(cursor: Value(7)));
      await pumpEventQueue();
      await newGroup(name: 'Other');
      await pumpEventQueue();
      await (database.delete(
        database.groups,
      )..where((row) => row.id.equals(id))).go();
      await pumpEventQueue();
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }

      expect(names, ['Lisbon', 'Porto', null]);
      expect(list, [1, 1, 2, 1], reason: 'The new name is in the list too');
    });

    test('many changes at once are read together', () async {
      final id = await newGroup();
      var events = 0;
      final subscription = groups.watch(id).listen((_) => events++);
      await pumpEventQueue();

      await Future.wait([
        for (var i = 0; i < 50; i++) groups.addPlaceholder(id, 'Tom $i'),
      ]);
      await pumpEventQueue();
      await subscription.cancel();

      expect(events, lessThan(50));
      expect((await read(id)).members, hasLength(51));
    });
  });
}
