import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/text_line.dart';
import 'package:uuid/uuid.dart';

/// A server, with what the contract has to change in it from outside.
abstract interface class ContractServer {
  /// Creates an account with an empty profile and signs it in on a new device.
  Future<ContractPerson> newPerson();

  Future<void> setStatus(String userId, String status);

  Future<void> setWritesToday(String userId, int writes);

  Future<void> setEpoch(int epoch);
}

/// Somebody with an account and an app.
abstract interface class ContractPerson {
  String get userId;
  SyncApi get api;

  /// Ends the sign-in on the device of [api].
  Future<void> signOut();
}

/// What every server has to do. It runs against the fake one and against the real one. Without that, the
/// tests with the fake one would prove little.
void syncApiContract(Future<ContractServer> Function() open) {
  late ContractServer server;
  late ContractPerson ana;
  late ContractPerson ben;
  var lastSeq = 0;
  final device = const Uuid().v4();

  setUpAll(() async {
    server = await open();
    ana = await server.newPerson();
    ben = await server.newPerson();
  });

  SyncRequest request(
    Json payload, {
    String? opId,
    int? seq,
    String? deviceId,
  }) => SyncRequest(
    function: 'save_profile',
    opId: opId ?? const Uuid().v4(),
    deviceId: deviceId ?? device,
    seq: seq ?? ++lastSeq,
    payload: payload,
  );

  Future<SyncResult> save(Json payload, {String? opId, int? seq}) async =>
      (await ana.api.save(request(payload, opId: opId, seq: seq))).result;

  Future<Json> profileOf(ContractPerson person) async =>
      (await person.api.overview()).me!;

  Future<Object?> name() async => (await profileOf(ana))['display_name'];

  Matcher failsWith(SyncProblem problem, String code) => throwsA(
    isA<SyncFailure>()
        .having((failure) => failure.problem, 'problem', problem)
        .having((failure) => failure.code, 'code', code),
  );
  final isRefused = failsWith(SyncProblem.rejected, 'invalid_payload');

  test('a new account has an empty profile', () async {
    final cleo = await server.newPerson();

    expect(await profileOf(cleo), {
      'id': cleo.userId,
      'display_name': null,
      'avatar_path': null,
      'default_currency': null,
      'locale': null,
      'status': 'active',
    });
  });

  test('a change is saved, and a missing key means "unchanged"', () async {
    final answer = await ana.api.save(
      request({
        'display_name': ' Ana Silva ',
        'default_currency': 'EUR',
        'locale': 'de',
      }),
    );
    expect((answer.result, answer.rev), (SyncResult.ok, null));

    expect(await save({'default_currency': 'INR'}), SyncResult.ok);
    expect(await save({'locale': null}), SyncResult.ok);
    expect(await save({}), SyncResult.ok);

    expect(
      await profileOf(ana),
      allOf(
        containsPair('display_name', 'Ana Silva'),
        containsPair('default_currency', 'INR'),
        containsPair('locale', null),
      ),
    );
  });

  test('what does not fit is refused and changes nothing', () async {
    await save({'display_name': 'Ana', 'default_currency': 'EUR'});
    final before = await profileOf(ana);

    for (final payload in <Json>[
      {'display_name': null},
      {'display_name': ''},
      {'display_name': '   '},
      {'display_name': 'x' * 51},
      {'display_name': '😀' * 51},
      {'display_name': 'An\na'},
      {'display_name': 'Ana\u0007'},
      {'display_name': 'Ana\u0085Berg'},
      {'display_name': '\u202eAna'},
      {'display_name': 'Ana\u2069'},
      {'display_name': '\u00a0Ana'},
      {'display_name': 'Ana\u3000'},
      {'display_name': 5},
      {'default_currency': null},
      {'default_currency': 'eur'},
      {'default_currency': 'EURO'},
      {'locale': 'German'},
      {'locale': ''},
      {'locale': 'de-${'x' * 8}-${'x' * 8}-${'x' * 8}-${'x' * 8}'},
      {'avatar_path': null},
      {'status': 'active'},
      {'display_name': 'Eve', 'nickname': 'Eve'},
      {'display_name': '${' ' * 65536}Eve'},
    ]) {
      await expectLater(save(payload), isRefused, reason: '$payload');
    }
    await expectLater(save({'display_name': 'Eve'}, seq: -1), isRefused);

    expect(await profileOf(ana), before);
  });

  test('a text with half a character or a zero is refused', () async {
    const name = 'display_name';
    await expectLater(
      save({name: '\ud83dAna'}),
      failsWith(SyncProblem.unknown, 'PGRST102'),
    );
    await expectLater(
      save({name: 'Ana\u0000'}),
      failsWith(SyncProblem.rejected, '22P05'),
    );
    // Nobody gets as far as the content.
    await expectLater(
      save({
        'list': [
          {'text': '\u0000'},
        ],
      }),
      failsWith(SyncProblem.rejected, '22P05'),
    );
  });

  test('every name that the app cleans is accepted as it is', () async {
    const special = [
      0x07, 0x09, 0x0A, 0x0D, 0x1F, 0x20, 0x7F, 0x85, 0x9F, 0xA0, 0xAD, //
      0x1680, 0x180E, 0x2000, 0x2007, 0x200B, 0x200D, 0x200E, 0x2028, 0x2029,
      0x202A, 0x202E, 0x202F, 0x205F, 0x2060, 0x2066, 0x2069, 0x206A, 0x3000,
      0xFEFF, 0xFFFE, 0x1F600, 0xE0001, 0x10FFFF,
    ];
    for (final code in special) {
      final character = String.fromCharCode(code);
      final typed = cleanLine('$character Ana${character}Berg $character');

      expect(
        await save({'display_name': typed}),
        SyncResult.ok,
        reason: 'U+${code.toRadixString(16)}',
      );
      expect(await name(), typed, reason: 'U+${code.toRadixString(16)}');
    }
    expect(await save({'display_name': '😀' * 50}), SyncResult.ok);
  });

  test('a large payload is no problem', () async {
    expect(await save({'display_name': '${' ' * 50000}Ana'}), SyncResult.ok);
    expect(await name(), 'Ana');
  });

  test('a repeated request counts once and gets the same answer', () async {
    final first = request({'display_name': 'First'});
    expect((await ana.api.save(first)).result, SyncResult.ok);
    await save({'display_name': 'Second'});

    expect((await ana.api.save(first)).result, SyncResult.ok);

    expect(await name(), 'Second');
  });

  test('of two requests from one device, the newer one wins', () async {
    final late = request({'display_name': 'Older'});
    await save({'display_name': 'Newer'});

    expect((await ana.api.save(late)).result, SyncResult.stale);
    expect((await ana.api.save(late)).result, SyncResult.stale);
    expect(
      await save({'display_name': 5}, seq: late.seq),
      SyncResult.stale,
      reason: 'Nobody looks at what a late request wants',
    );
    expect(await name(), 'Newer');

    // The same number is not late.
    expect(await save({'locale': 'en'}, seq: lastSeq), SyncResult.ok);
  });

  test('the numbers of devices and people have nothing to do with each '
      'other', () async {
    final opId = const Uuid().v4();
    await save({'display_name': 'Ana'}, opId: opId);

    final laptop = await ana.api.save(
      request(
        {'display_name': 'Ana on the laptop'},
        seq: 0,
        deviceId: const Uuid().v4(),
      ),
    );
    final other = await ben.api.save(
      request({'display_name': 'Ben'}, seq: 0, opId: opId),
    );

    expect((laptop.result, other.result), (SyncResult.ok, SyncResult.ok));
    expect(await name(), 'Ana on the laptop');
    expect((await profileOf(ben))['display_name'], 'Ben');
  });

  test('a refused request can be sent again', () async {
    final opId = const Uuid().v4();
    await expectLater(save({'display_name': ''}, opId: opId), isRefused);

    expect(await save({'display_name': 'Better'}, opId: opId), SyncResult.ok);
    expect(await name(), 'Better');
  });

  test('2,000 changes a day are enough', () async {
    final known = request({'display_name': 'Known'});
    await ana.api.save(known);
    await server.setWritesToday(ana.userId, 1999);

    expect(await save({'display_name': 'The last one'}), SyncResult.ok);
    await expectLater(
      save({'display_name': 'One more'}),
      failsWith(SyncProblem.later, 'daily_limit'),
    );
    expect((await ana.api.save(known)).result, SyncResult.ok);
    expect(await name(), 'The last one');

    await server.setWritesToday(ana.userId, 0);
    expect(await save({'display_name': 'Next day'}), SyncResult.ok);
  });

  test('a disabled account changes nothing but sees why', () async {
    await server.setStatus(ben.userId, 'disabled');

    await expectLater(
      ben.api.save(request({'display_name': 'Benny'})),
      failsWith(SyncProblem.accountDisabled, 'account_disabled'),
    );
    expect(
      await profileOf(ben),
      allOf(
        containsPair('status', 'disabled'),
        isNot(containsPair('display_name', 'Benny')),
      ),
    );
  });

  test('a restored backup has another epoch', () async {
    final before = (await ana.api.overview()).epoch;
    await server.setEpoch(before + 1);
    addTearDown(() => server.setEpoch(before));

    expect((await ana.api.overview()).epoch, before + 1);
  });

  test('a function that the server does not have is an unknown error', () {
    expect(
      ana.api.save(
        SyncRequest(
          function: 'save_nothing',
          opId: const Uuid().v4(),
          deviceId: device,
          seq: ++lastSeq,
          payload: const {},
        ),
      ),
      failsWith(SyncProblem.unknown, 'PGRST202'),
    );
  });

  test('after a sign-out nothing is sent and no answer counts', () async {
    final cleo = await server.newPerson();
    final isSignInAgain = failsWith(SyncProblem.signInAgain, 'not_signed_in');

    final answers = [
      expectLater(cleo.api.overview(), isSignInAgain),
      expectLater(cleo.api.save(request({'display_name': ''})), isSignInAgain),
    ];
    await cleo.signOut();
    await Future.wait(answers);

    await expectLater(cleo.api.overview(), isSignInAgain);
    await expectLater(
      cleo.api.save(request({'display_name': 'Cleo'})),
      isSignInAgain,
    );
  });
}
