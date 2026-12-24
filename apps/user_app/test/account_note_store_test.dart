import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/features/auth/data/account_note_store.dart';

import 'support/auth_device.dart';
import 'support/console.dart';

void main() {
  late Map<String, String> saved;
  late AccountNoteStore store;

  setUp(() {
    saved = {};
    store = AccountNoteStore(FakePreferences(saved));
  });

  Matcher isNote(String? userId, [Set<String> toEmpty = const {}]) =>
      isA<AccountNote>()
          .having((note) => note.userId, 'user', userId)
          .having((note) => note.toEmpty, 'to empty', toEmpty);

  test('is empty on a new device, and reading writes nothing', () async {
    final note = await store.read();

    expect(note, isNote(null));
    expect(saved, isEmpty);
  });

  test('keeps who uses the device and what is still to be emptied', () async {
    await store.update((note) => note.signedIn('ana'));
    await store.update((note) => note.signedOut('ana'));
    await store.update((note) => note.signedIn('ben'));

    // A new start of the app.
    final note = await AccountNoteStore(FakePreferences(saved)).read();

    expect(note, isNote('ben', {'ana'}));
    expect(saved, hasLength(1));
  });

  test('a sign-out removes the person and sets the mark in one step', () async {
    final written = <String>[];
    await store.update((note) => note.signedIn('ana'));
    store = AccountNoteStore(
      FakePreferences(saved, after: () => written.add(saved.values.single)),
    );

    await store.update((note) => note.signedOut('ana'));

    expect(written, ['{"user":null,"to_empty":["ana"]}']);
  });

  test('signing in again takes the own mark away, but no other', () {
    const note = AccountNote(toEmpty: {'ana', 'ben'});

    expect(note.signedIn('ana'), isNote('ana', {'ben'}));
  });

  test('signing out one person leaves another one signed in', () {
    const note = AccountNote(userId: 'ben');

    expect(note.signedOut('ana'), isNote('ben', {'ana'}));
  });

  test('keeps why nobody is signed in, until the next sign-in', () async {
    await store.update((note) => note.signedOut('ben'));
    await store.update((note) => note.signedIn('ana'));
    expect((await store.read()).isEndedByServer, isFalse);

    await store.update((note) => note.locked(isEndedByServer: true));
    await store.update((note) => note.emptied('ben'));
    // Another tab, or a new start.
    final note = await AccountNoteStore(FakePreferences(saved)).read();
    expect(note, isNote(null));
    expect(note.isEndedByServer, isTrue);

    expect(note.signedIn('ana').isEndedByServer, isFalse);
    expect(note.signedOut('ana').isEndedByServer, isFalse);
  });

  test('emptied data loses its mark', () {
    const note = AccountNote(userId: 'cleo', toEmpty: {'ana', 'ben'});

    expect(note.emptied('ana'), isNote('cleo', {'ben'}));
  });

  test('two changes at the same time are both kept', () async {
    await Future.wait([
      store.update((note) => note.signedOut('ana')),
      store.update((note) => note.signedOut('ben')),
    ]);

    expect(await store.read(), isNote(null, {'ana', 'ben'}));
  });

  test('sees what another tab has written in the meantime', () async {
    await store.update((note) => note.signedIn('ana'));

    await AccountNoteStore(FakePreferences(saved))
        .update((note) => note.signedIn('ben'));

    expect((await store.read()).userId, 'ben');
  });

  test('a failed write reaches the caller, and the next one works', () async {
    var isFull = true;
    store = AccountNoteStore(
      FakePreferences(
        saved,
        before: () async => isFull ? throw StateError('full') : null,
      ),
    );

    await expectLater(
      store.update((note) => note.signedIn('ana')),
      throwsStateError,
    );
    isFull = false;
    await store.update((note) => note.signedIn('ana'));

    expect((await store.read()).userId, 'ana');
  });

  test(
    'a failed read reaches the caller, and nothing is overwritten',
    () async {
      await store.update((note) => note.signedOut('ana'));
      final before = {...saved};
      store = AccountNoteStore(
        FakePreferences(saved, onRead: () => throw StateError('out of reach')),
      );

      await expectLater(store.read(), throwsStateError);
      await expectLater(
        store.update((note) => note.signedIn('ben')),
        throwsStateError,
      );

      expect(saved, before);
    },
  );

  for (final content in [
    '',
    'ana@example.com',
    '[]',
    '{}',
    '{"user": 7, "to_empty": []}',
    '{"user": "ana@example.com", "to_empty": null}',
  ]) {
    test('unreadable content counts as empty: $content', () async {
      await store.update((note) => note.signedIn('ana'));
      saved[saved.keys.single] = content;

      final console = await consoleOf(() async {
        expect(await store.read(), isNote(null));
      });

      expect(
        console,
        startsWith('The note who uses this device is unreadable'),
      );
      expect(console, isNot(contains('ana@example.com')));
    });
  }
}
