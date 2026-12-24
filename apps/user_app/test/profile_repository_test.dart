import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/domain/profile.dart';

import 'support/memory_databases.dart';

const ana = 'ana-id';

void main() {
  late AppDatabase database;
  late ProfileRepository profiles;

  setUp(() {
    database = MemoryDatabases().open(ana);
    addTearDown(database.close);
    profiles = ProfileRepository(database, ana);
  });

  Future<OutboxRow?> change() =>
      database.select(database.outbox).getSingleOrNull();

  Future<Json> payload() async => (await change())!.fields;

  Future<int> lastSeq() async =>
      (await database.select(database.syncState).getSingle()).lastSeq;

  /// The server knows the profile as it is here.
  Future<void> forgetChange() => database.delete(database.outbox).go();

  test('nothing is known before the first sync or the first change', () async {
    expect(await profiles.watch().first, isNull);

    await profiles.save(displayName: 'Ana', defaultCurrency: 'EUR');

    expect(
      await profiles.watch().first,
      const Profile(id: ana, displayName: 'Ana', defaultCurrency: 'EUR'),
    );
  });

  test('a change is shown and waits to be sent', () async {
    final seen = <Profile?>[];
    final changes = profiles.watch().listen(seen.add);
    addTearDown(changes.cancel);
    await pumpEventQueue();

    await profiles.save(displayName: '  Ana\nSilva ', defaultCurrency: 'EUR');
    await pumpEventQueue();
    await profiles.saveLocale('de');
    await pumpEventQueue();

    expect(seen, const [
      null,
      Profile(id: ana, displayName: 'Ana Silva', defaultCurrency: 'EUR'),
      Profile(
        id: ana,
        displayName: 'Ana Silva',
        defaultCurrency: 'EUR',
        locale: 'de',
      ),
    ]);
    expect(await payload(), {
      'display_name': 'Ana Silva',
      'default_currency': 'EUR',
      'locale': 'de',
    });
    expect((await change())!.seq, 2);
    expect(await lastSeq(), 2);
  });

  test('every change gets a new name and number', () async {
    await profiles.save(displayName: 'First');
    final first = (await change())!;
    await profiles.save(displayName: 'Second');
    final second = (await change())!;

    expect(second.opId, isNot(first.opId));
    expect(second.seq, greaterThan(first.seq));
    expect(await payload(), {'display_name': 'Second'});
  });

  test('only what is new is sent', () async {
    await profiles.save(displayName: 'Ana', defaultCurrency: 'EUR');
    await forgetChange();

    await profiles.save(displayName: 'Ana', defaultCurrency: 'EUR');
    await profiles.saveLocale(null);
    expect(await change(), isNull);

    await profiles.save(displayName: 'Ana', defaultCurrency: 'INR');
    expect(await payload(), {'default_currency': 'INR'});
  });

  test('while something waits, what is not new still stays out', () async {
    await profiles.save(displayName: 'Ana', defaultCurrency: 'EUR');
    await forgetChange();

    // A form with both fields. The person changes only the currency, twice.
    await profiles.save(displayName: 'Ana', defaultCurrency: 'INR');
    await profiles.save(displayName: 'Ana', defaultCurrency: 'USD');

    expect(await payload(), {'default_currency': 'USD'});
  });

  test('the old value again replaces one that still waits', () async {
    await profiles.save(displayName: 'Ana');
    await forgetChange();
    await profiles.save(displayName: 'Typo');

    await profiles.save(displayName: 'Ana');

    expect(await payload(), {'display_name': 'Ana'});
  });

  test('the same value again is a new try for a rejected one', () async {
    await profiles.save(displayName: 'Ana');
    await database
        .update(database.outbox)
        .write(const OutboxCompanion(state: Value(OutboxState.rejected)));

    await profiles.save(displayName: 'Ana');

    expect((await change())!.state, OutboxState.waiting);
    expect(await payload(), {'display_name': 'Ana'});
  });

  test('before the first sync even an empty language is a choice', () async {
    await profiles.saveLocale(null);

    expect(await payload(), {'locale': null});
  });

  // Otherwise the app would ask somebody for a name that the server has.
  test('a language before the first sync is no profile', () async {
    await profiles.saveLocale('de');
    expect(await payload(), {'locale': 'de'});
    expect(await profiles.watch().first, isNull);

    await profiles.saveLocale('en');
    expect(await payload(), {'locale': 'en'});
    expect(await profiles.watch().first, isNull);

    await profiles.save(displayName: 'Ana', defaultCurrency: 'EUR');
    expect(await payload(), {
      'locale': 'en',
      'display_name': 'Ana',
      'default_currency': 'EUR',
    });
    expect(
      await profiles.watch().first,
      const Profile(
        id: ana,
        displayName: 'Ana',
        defaultCurrency: 'EUR',
        locale: 'en',
      ),
    );
  });

  test(
    'without a name a synced profile is known, an outdated one not',
    () async {
      await database
          .into(database.profiles)
          .insert(ProfilesCompanion.insert(id: ana));
      expect((await profiles.watch().first)!.isSetUp, isFalse);
      await profiles.saveLocale('de');
      expect(
        await profiles.watch().first,
        const Profile(id: ana, locale: 'de'),
      );

      await database
          .update(database.profiles)
          .write(const ProfilesCompanion(isOutdated: Value(true)));
      expect(await profiles.watch().first, isNull);
    },
  );

  test('the language can be cleared', () async {
    await profiles.save(displayName: 'Ana', defaultCurrency: 'EUR');
    await profiles.saveLocale('de');
    await forgetChange();

    await profiles.saveLocale(null);

    expect(await payload(), {'locale': null});
    expect((await profiles.watch().first)!.locale, isNull);
  });

  test('a picture from the server stays', () async {
    await database
        .into(database.profiles)
        .insert(
          ProfilesCompanion.insert(
            id: ana,
            avatarPath: const Value('ana-id/picture.jpg'),
          ),
        );

    await profiles.save(displayName: 'Ana');

    final row = await database.select(database.profiles).getSingle();
    expect(row.avatarPath, 'ana-id/picture.jpg');
  });

  test('what the server would refuse is a mistake of the form', () async {
    for (final save in [
      () => profiles.save(displayName: ' \n '),
      () => profiles.save(displayName: 'x' * 51),
      () => profiles.save(displayName: 'Ana', defaultCurrency: 'eur'),
      () => profiles.save(defaultCurrency: '€'),
      () => profiles.saveLocale('German'),
      () => profiles.saveLocale('de${'-Latn' * 8}'),
    ]) {
      await expectLater(save, throwsArgumentError);
    }

    expect(await profiles.watch().first, isNull);
    expect(await change(), isNull);
  });

  test('the largest profile is far below the limit of the server', () async {
    await profiles.save(displayName: '😀' * 50, defaultCurrency: 'EUR');
    await profiles.saveLocale('de-${'x' * 8}-${'x' * 8}-${'x' * 8}');

    expect(utf8.encode((await change())!.payload).length, lessThan(1000));
    expect(await payload(), hasLength(3));
  });

  test('a name is checked as it will be saved', () {
    expect(nameProblemOf(''), NameProblem.empty);
    expect(nameProblemOf(' \u00a0\n\u202e'), NameProblem.empty);
    expect(nameProblemOf('A'), isNull);
    expect(nameProblemOf('  ${'😀' * 50}  '), isNull);
    expect(nameProblemOf('😀' * 51), NameProblem.tooLong);
  });
}
