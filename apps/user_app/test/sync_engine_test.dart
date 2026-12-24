import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_engine.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:uuid/uuid.dart';

import 'support/console.dart';
import 'support/fake_sync_server.dart';
import 'support/sync_device.dart';

const ana = 'ana-id';
const offline = SyncFailure(SyncProblem.offline, 'no_answer');

void main() {
  late FakeSyncServer server;
  late SyncDevice phone;
  late SyncDevice laptop;

  setUp(() {
    server = FakeSyncServer();
    phone = SyncDevice(server, ana);
    laptop = SyncDevice(server, ana);
  });

  Object? saved() => savedProfile(server, ana);

  /// Something else changes the profile at the server.
  Future<void> typeOnLaptop(String name) async {
    await laptop.profiles.save(displayName: name);
    expect(await laptop.engine.run(), isNull);
  }

  group('sending', () {
    test('a change reaches the server and the other device', () async {
      await phone.profiles.save(displayName: 'Ana', defaultCurrency: 'EUR');

      expect(await phone.engine.run(), isNull);
      expect(await laptop.engine.run(), isNull);

      expect(saved(), ('Ana', 'EUR', null));
      expect(await laptop.profile(), ('Ana', 'EUR', null));
      expect(await phone.change(), isNull);
    });

    test('many changes become one request', () async {
      for (var i = 0; i < 10; i++) {
        await phone.profiles.save(displayName: 'Ana $i');
      }
      await phone.profiles.saveLocale('de');

      await phone.engine.run();

      expect(server.requests.single.payload, {
        'display_name': 'Ana 9',
        'locale': 'de',
      });
    });

    test('two devices change different things offline: both count', () async {
      await phone.profiles.save(displayName: 'Ana', defaultCurrency: 'EUR');
      await phone.engine.run();
      await laptop.engine.run();

      await phone.profiles.save(displayName: 'Ana Silva');
      await laptop.profiles.save(defaultCurrency: 'INR');
      await phone.engine.run();
      await laptop.engine.run();

      expect(saved(), ('Ana Silva', 'INR', null));
      // The change of the laptop has kept out the new name at first.
      expect(await laptop.profile(), ('Ana Silva', 'INR', null));
    });

    test('of the same thing, the last one to arrive counts', () async {
      await phone.profiles.save(displayName: 'Phone');
      await laptop.profiles.save(displayName: 'Laptop');

      await laptop.engine.run();
      await phone.engine.run();
      await laptop.engine.run();

      expect(saved(), ('Phone', null, null));
      expect(await laptop.profile(), ('Phone', null, null));
    });

    test('a retry after a lost answer does not undo what somebody else did '
        'since', () async {
      await phone.profiles.save(displayName: 'Phone');
      phone.api.onSave = (request, send) async {
        await send();
        throw offline;
      };
      expect(await phone.engine.run(), SyncProblem.offline);
      expect((await phone.change())!.state, OutboxState.waiting);
      await typeOnLaptop('Laptop');

      phone.api.onSave = null;
      expect(await phone.engine.run(), isNull);

      expect(saved(), ('Laptop', null, null));
      expect(await phone.profile(), ('Laptop', null, null));
      expect(await phone.change(), isNull);
    });

    test('a change during a request is sent after it', () async {
      await phone.profiles.save(displayName: 'First');
      phone.api.onSave = (request, send) async {
        phone.api.onSave = null;
        final answer = await send();
        await phone.profiles.save(displayName: 'Second');
        return answer;
      };

      expect(await phone.engine.run(), isNull);

      expect(
        [
          for (final request in server.requests)
            request.payload['display_name'],
        ],
        ['First', 'Second'],
      );
      expect(saved(), ('Second', null, null));
      expect(await phone.profile(), ('Second', null, null));
    });

    test('two tabs that send at once are no problem', () async {
      await phone.profiles.save(displayName: 'Ana');

      final results = await Future.wait([
        phone.engine.run(),
        phone.newEngine().run(),
      ]);

      expect(results, [null, null]);
      expect(server.writesToday[ana], 1);
      expect(await phone.change(), isNull);
      expect(await phone.profile(), ('Ana', null, null));
    });
  });

  group('loading', () {
    test('keeps out the profile while a change waits', () async {
      await typeOnLaptop('Laptop');
      server.writesToday[ana] = 2000;
      await phone.profiles.save(displayName: 'Phone');

      expect(await phone.engine.run(), SyncProblem.later);

      expect(await phone.profile(), ('Phone', null, null));
    });

    test('keeps out an answer that is older than a change', () async {
      await typeOnLaptop('Before');
      phone.api.onOverview = (send) async {
        phone.api.onOverview = null;
        final old = await send();
        await phone.profiles.save(displayName: 'After');
        // This tab stops now. Its last step must not undo the new name.
        phone.api.onSave = (request, send) => throw offline;
        return old;
      };

      expect(await phone.engine.run(), SyncProblem.offline);

      expect(await phone.profile(), ('After', null, null));
    });

    test('keeps out an answer that is older than what another tab has '
        'sent', () async {
      await typeOnLaptop('Before');
      phone.api.onOverview = (send) async {
        phone.api.onOverview = null;
        final old = await send();
        await phone.profiles.save(displayName: 'After');
        expect(await phone.newEngine().run(), isNull);
        return old;
      };

      expect(await phone.engine.run(), isNull);
      expect(await phone.profile(), ('After', null, null));

      // The same when the change waited already before the question.
      await phone.profiles.save(displayName: 'Later');
      phone.api.onOverview = (send) async {
        phone.api.onOverview = null;
        final old = await send();
        expect(await phone.newEngine().run(), isNull);
        return old;
      };
      expect(await phone.engine.run(), isNull);
      expect(await phone.profile(), ('Later', null, null));
    });

    test('changes nothing for the profile of somebody else', () async {
      await typeOnLaptop('Ana');
      await phone.engine.run();

      for (final me in <Json?>[
        null,
        {...server.profileOf('ben-id'), 'display_name': 'Ben'},
      ]) {
        phone.api.onOverview = (send) async => SyncOverview(
          epoch: 99,
          me: me,
          groups: const {},
          friends: const [],
          outgoingRequests: const [],
          incomingRequests: const [],
        );
        expect(await phone.engine.run(), SyncProblem.signInAgain);
      }

      expect(await phone.profile(), ('Ana', null, null));
      final state = await phone.database
          .select(phone.database.syncState)
          .getSingle();
      expect(state.epoch, 1);
    });

    test('stops when somebody else signs in meanwhile', () async {
      await typeOnLaptop('Ana');
      await phone.profiles.saveLocale('de');
      phone.api.onOverview = (send) {
        final answer = send();
        phone.connection.signedIn = 'ben-id';
        return answer;
      };

      expect(await phone.engine.run(), SyncProblem.signInAgain);

      expect(await phone.profile(), (null, null, 'de'));
      expect((await phone.change())!.state, OutboxState.waiting);
      expect(server.requests, hasLength(1), reason: 'Only the laptop');
    });
  });

  group('a disabled account', () {
    setUp(() async {
      await typeOnLaptop('Ana');
      await phone.engine.run();
      await phone.profiles.save(displayName: 'New');
    });

    test('keeps its data and its changes', () async {
      server.profileOf(ana)['status'] = 'disabled';

      expect(await phone.engine.run(), SyncProblem.accountDisabled);

      expect(await phone.profile(), ('New', null, null));
      expect((await phone.change())!.state, OutboxState.waiting);
    });

    test('is noticed when nothing waits', () async {
      expect(await phone.engine.run(), isNull);
      server.profileOf(ana)
        ..['status'] = 'disabled'
        ..['display_name'] = null;

      expect(await phone.engine.run(), SyncProblem.accountDisabled);

      expect(await phone.profile(), ('New', null, null));
    });

    test('also when that happens between two requests', () async {
      phone.api.onSave = (request, send) {
        server.profileOf(ana)['status'] = 'disabled';
        return send();
      };

      expect(await phone.engine.run(), SyncProblem.accountDisabled);
      expect((await phone.change())!.state, OutboxState.waiting);

      server.profileOf(ana)['status'] = 'active';
      phone.api.onSave = null;
      expect(await phone.engine.run(), isNull);
      expect(saved(), ('New', null, null));
    });
  });

  group('a late request', () {
    /// The server has seen a newer number from this device.
    Future<void> jumpAhead(int seq) async {
      final state = await phone.database
          .select(phone.database.syncState)
          .getSingle();
      await phone.connection.save(
        SyncRequest(
          function: 'save_profile',
          opId: const Uuid().v4(),
          deviceId: state.deviceId,
          seq: seq,
          payload: const {'display_name': 'Copy'},
        ),
      );
    }

    test('goes out again at once when it is still the one that '
        'waits', () async {
      // For example 5,000 changes since the backup that this phone was made from.
      await jumpAhead(5000);
      await phone.profiles.save(displayName: 'Ana'); // Number 1.
      final first = (await phone.change())!;

      expect(await phone.engine.run(), isNull);

      expect(saved(), ('Ana', null, null));
      final [_, late, again] = server.requests;
      expect((late.opId, late.seq), (first.opId, 1));
      expect(again.opId, isNot(first.opId));
      expect(again.seq, greaterThan(5000));
    });

    test('never counts as saved, however often', () async {
      await phone.profiles.save(displayName: 'Ana');
      final sent = <SyncRequest>[];
      phone.api.onSave = (request, send) async {
        sent.add(request);
        return const SyncAnswer(SyncResult.stale);
      };

      for (var i = 0; i < 2 * SyncEngine.maxTries; i++) {
        expect(await phone.engine.run(), SyncProblem.later);
      }
      expect((await phone.change())!.state, OutboxState.waiting);
      expect(await phone.profile(), ('Ana', null, null));
      // Not round and round in one run.
      expect(sent.length, lessThan(3 * SyncEngine.maxTries));
      expect({
        for (final request in sent) request.opId,
      }, hasLength(sent.length));

      phone.api.onSave = null;
      expect(await phone.engine.run(), isNull);
      expect(saved(), ('Ana', null, null));
    });

    test('does not matter when there is a newer change', () async {
      await phone.profiles.save(displayName: 'Old');
      phone.api.onSave = (request, send) async {
        phone.api.onSave = null;
        await phone.profiles.save(displayName: 'New');
        return const SyncAnswer(SyncResult.stale);
      };

      expect(await phone.engine.run(), isNull);

      expect(server.requests.single.payload, {'display_name': 'New'});
      expect(saved(), ('New', null, null));
    });
  });

  test('a change of something that is gone is no longer sent', () async {
    await phone.profiles.save(displayName: 'Ana');
    phone.api.onSave = (request, send) async =>
        const SyncAnswer(SyncResult.gone);

    expect(await phone.engine.run(), isNull);

    expect(await phone.change(), isNull);
  });

  group('a rejected change', () {
    /// The app would never send this. A newer server could refuse something else in the same way.
    Future<void> rejectName() async {
      await typeOnLaptop('Ana');
      await phone.engine.run();
      await phone.profiles.save(displayName: 'Refused');
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT422', 'invalid_payload');
      await consoleOf(() async => expect(await phone.engine.run(), isNull));
      phone.api.onSave = null;
    }

    test('stays visible and is not sent again', () async {
      await rejectName();

      expect(await phone.engine.run(), isNull);

      final change = (await phone.change())!;
      expect(
        (change.state, change.lastError),
        (OutboxState.rejected, 'invalid_payload'),
      );
      expect(await phone.profile(), ('Refused', null, null));
      expect(server.requests, hasLength(1), reason: 'Only the laptop');
    });

    test('keeps out only what it changes itself', () async {
      await rejectName();
      await laptop.profiles.save(displayName: 'Laptop', defaultCurrency: 'INR');
      await laptop.engine.run();

      expect(await phone.engine.run(), isNull);
      expect(await phone.profile(), ('Refused', 'INR', null));

      await phone.engine.discard(OutboxKind.profile, ana);
      expect(await phone.engine.run(), isNull);
      expect(await phone.profile(), ('Laptop', 'INR', null));
    });

    test('does not keep a new device from getting the profile', () async {
      await laptop.profiles.save(displayName: 'Ana', defaultCurrency: 'EUR');
      await laptop.engine.run();
      // The language can be chosen before the first sync.
      await phone.profiles.saveLocale('de');
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('PT422', 'invalid_payload');
      await consoleOf(phone.engine.run);

      expect(await phone.engine.run(), isNull);

      expect(await phone.profile(), ('Ana', 'EUR', 'de'));
      expect((await phone.profiles.watch().first)?.isSetUp, isTrue);
    });

    test('"Try again" sends it once more', () async {
      await rejectName();

      await phone.engine.retry(OutboxKind.profile, ana);
      expect(await phone.engine.run(), isNull);

      expect(saved(), ('Refused', null, null));
      expect(await phone.change(), isNull);
    });

    test('"Discard" brings back what the others see', () async {
      await rejectName();

      await phone.engine.discard(OutboxKind.profile, ana);
      expect(await phone.engine.run(), isNull);

      expect(await phone.profile(), ('Ana', null, null));
      expect(await phone.change(), isNull);
    });

    test('typed again after a "Discard" without a connection, it '
        'counts', () async {
      await rejectName();
      phone.api.onOverview = (send) => throw offline;
      await phone.engine.discard(OutboxKind.profile, ana);
      expect(await phone.engine.run(), SyncProblem.offline);

      // The page still shows this name.
      await phone.profiles.save(displayName: 'Refused');
      phone.api.onOverview = null;
      expect(await phone.engine.run(), isNull);
      expect(saved(), ('Refused', null, null));

      // From here on, the device knows again what the server has.
      await phone.profiles.save(displayName: 'Refused');
      expect(await phone.change(), isNull);
    });

    test('neither of the two touches a change that waits', () async {
      await phone.profiles.save(displayName: 'Ana');
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('XX000', 'unknown');
      await consoleOf(phone.engine.run);
      final before = await phone.change();
      expect((before!.state, before.tries), (OutboxState.waiting, 1));

      await phone.engine.discard(OutboxKind.profile, ana);
      await phone.engine.retry(OutboxKind.profile, ana);
      await laptop.engine.discard(OutboxKind.profile, ana);
      await laptop.engine.retry(OutboxKind.profile, ana);

      expect(await phone.change(), before);
      expect(await laptop.change(), isNull);
    });

    test('a better value replaces it', () async {
      await rejectName();

      await phone.profiles.save(displayName: 'Better');
      expect((await phone.change())!.lastError, isNull);
      expect(await phone.engine.run(), isNull);

      expect(saved(), ('Better', null, null));
    });

    test('an answer to an older change does not reject a newer one', () async {
      await phone.profiles.save(displayName: 'Refused');
      phone.api.onSave = (request, send) async {
        phone.api.onSave = null;
        await phone.profiles.save(displayName: 'Better');
        throw SyncFailure.ofServer('PT422', 'invalid_payload');
      };

      await consoleOf(() async => expect(await phone.engine.run(), isNull));

      expect(saved(), ('Better', null, null));
    });
  });

  group('an unknown error', () {
    test('counts as rejected after five times in a row', () async {
      await phone.profiles.save(displayName: 'Ana');
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('XX000', 'Ana broke it');

      final console = await consoleOf(() async {
        for (var i = 1; i < SyncEngine.maxTries; i++) {
          expect(await phone.engine.run(), SyncProblem.later);
          final change = (await phone.change())!;
          expect((change.state, change.tries), (OutboxState.waiting, i));
        }
        expect(await phone.engine.run(), isNull);
      });

      final change = (await phone.change())!;
      expect((change.state, change.lastError), (OutboxState.rejected, 'XX000'));
      expect(console, contains('[XX000]'));
      expect(console, isNot(contains('Ana')));
    });

    test('counts from the start after any other answer', () async {
      await phone.profiles.save(displayName: 'Ana');
      const unknown = SyncFailure(SyncProblem.unknown, 'XX000');
      await consoleOf(() async {
        for (final answer in <SyncAnswer Function()>[
          () => throw const SyncFailure(SyncProblem.later, '503'),
          () => const SyncAnswer(SyncResult.stale),
        ]) {
          for (var i = 0; i < 2 * SyncEngine.maxTries; i++) {
            phone.api.onSave = (request, send) async =>
                i.isEven ? throw unknown : answer();
            expect(await phone.engine.run(), SyncProblem.later);
          }
        }
      });

      expect((await phone.change())!.state, OutboxState.waiting);
    });

    test('in between, a new change starts to count again', () async {
      phone.api.onSave = (request, send) =>
          throw SyncFailure.ofServer('XX000', '');
      await consoleOf(() async {
        for (var i = 0; i < 2 * SyncEngine.maxTries; i++) {
          await phone.profiles.save(displayName: 'Ana $i');
          expect(await phone.engine.run(), SyncProblem.later);
        }
      });

      expect((await phone.change())!.tries, 1);
    });

    test('of the first question ends the run, and nothing is sent', () async {
      await phone.profiles.save(displayName: 'Ana');
      phone.api.onOverview = (send) => throw const SyncFailure.unknownAnswer();

      await consoleOf(
        () async => expect(await phone.engine.run(), SyncProblem.later),
      );

      expect(server.requests, isEmpty);
      expect((await phone.change())!.tries, 0);
    });
  });

  test('after the limit of the day, the changes of others still '
      'arrive', () async {
    await typeOnLaptop('Laptop');
    server.writesToday[ana] = 2000;
    await phone.profiles.saveLocale('de');

    expect(await phone.engine.run(), SyncProblem.later);
    server.writesToday[ana] = 0;
    expect(await phone.engine.run(), isNull);

    expect(await phone.profile(), ('Laptop', null, 'de'));
  });

  group('after a restored backup', () {
    test('everything loads again', () async {
      await phone.profiles.save(displayName: 'Before');
      await phone.engine.run();
      final restore = server.backup();
      await phone.profiles.save(displayName: 'After');
      await phone.engine.run();

      restore();
      expect(await phone.engine.run(), isNull);

      expect(await phone.profile(), ('Before', null, null));
    });

    test('a change that waits survives and is sent', () async {
      await phone.profiles.save(displayName: 'Before', defaultCurrency: 'EUR');
      await phone.engine.run();
      final restore = server.backup();
      await phone.profiles.save(displayName: 'Waiting');

      restore();
      phone.api.onSave = (request, send) => throw offline;
      expect(await phone.engine.run(), SyncProblem.offline);
      expect(await phone.profile(), ('Waiting', 'EUR', null));

      phone.api.onSave = null;
      expect(await phone.engine.run(), isNull);
      expect(saved(), ('Waiting', 'EUR', null));
    });
  });

  test('a closed database ends the run with an error', () async {
    phone.api.onOverview = (send) async {
      await phone.database.close();
      return send();
    };

    await expectLater(phone.engine.run(), throwsStateError);
  });
}
