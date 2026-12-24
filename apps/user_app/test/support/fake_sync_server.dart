import 'dart:convert';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/core/sync/sync_providers.dart';

/// Follows the same rules as the functions in supabase/migrations. `sync_api_contract.dart` compares the
/// two.
class FakeSyncServer {
  final _profiles = <String, Json>{};
  final _answers = <(String user, String op), Json>{};
  final _counters = <(String user, String device, String row), int>{};

  /// It changes when the data comes from a backup.
  int epoch = 1;

  /// The changes of today, by person.
  final writesToday = <String, int>{};

  /// Every change that has reached the server, also the refused ones.
  final requests = <SyncRequest>[];

  /// When set, every request waits for it, like for a slow server.
  Future<void>? answer;

  /// When set, every request fails with it.
  SyncProblem? problem;

  /// Whether the server accepts no change, whatever is in it. Everything else works.
  bool refusesChanges = false;

  /// The profile of [userId]. It exists as soon as somebody asks for it.
  Json profileOf(String userId) => _profiles[userId] ??= {
    'id': userId,
    'display_name': null,
    'avatar_path': null,
    'default_currency': null,
    'locale': null,
    'status': 'active',
  };

  /// Fills in the profile of [userId], as if they had done it on another device.
  void setUpProfile(String userId, {String name = 'Mara'}) =>
      profileOf(userId)
          .addAll({'display_name': name, 'default_currency': 'EUR'});

  /// Saves everything and returns what brings it back, like a restored backup of the real database.
  void Function() backup() {
    final profiles = {
      for (final MapEntry(:key, :value) in _profiles.entries) key: {...value},
    };
    final answers = {..._answers};
    final counters = {..._counters};
    return () {
      _profiles
        ..clear()
        ..addAll({
          for (final MapEntry(:key, :value) in profiles.entries)
            key: {...value},
        });
      _answers
        ..clear()
        ..addAll(answers);
      _counters
        ..clear()
        ..addAll(counters);
      epoch++;
    };
  }

  /// The app of [userId], who is signed in there.
  FakeSyncApi connect(String userId) => FakeSyncApi._(this, userId);

  /// Puts this server into an app.
  Override get override =>
      syncApiProvider.overrideWith((ref, userId) => connect(userId));

  Json _overview(String userId) => {'epoch': epoch, 'me': profileOf(userId)};

  Json _save(String user, SyncRequest request) {
    requests.add(request);
    if (profileOf(user)['status'] != 'active') {
      throw SyncFailure.ofServer('PT403', 'account_disabled');
    }
    if (request.seq < 0 ||
        jsonEncode(request.payload).length >= 65536 ||
        refusesChanges) {
      throw _invalid;
    }
    if (_answers[(user, request.opId)] case final answer?) return answer;
    final writes = (writesToday[user] ?? 0) + 1;
    if (writes > 2000) throw SyncFailure.ofServer('PT429', 'daily_limit');

    // An error undoes everything. So nothing is written before the last check.
    final check = switch (request.function) {
      'save_profile' => _checkProfile,
      _ => throw SyncFailure.ofServer('PGRST202', 'No such function'),
    };
    final counter = (user, request.deviceId, user);
    final isLate = request.seq < (_counters[counter] ?? 0);
    if (!isLate) {
      profileOf(user).addAll(check(request.payload));
      _counters[counter] = request.seq;
    }
    writesToday[user] = writes;
    return _answers[(user, request.opId)] = {
      'status': isLate ? 'stale' : 'ok',
      'rev': null,
    };
  }

  static final _invalid = SyncFailure.ofServer('PT422', 'invalid_payload');
  static final _notAllowed = RegExp(
    r'^\s|\s$|[\x00-\x1F\x7F-\x9F\u2028-\u202E\u2066-\u2069]',
  );
  static final _currency = RegExp(r'^[A-Z]{3}$');
  static final _locale = RegExp(r'^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$');

  static Json _checkProfile(Json payload) => {
    for (final MapEntry(:key, :value) in payload.entries)
      key: switch ((key, value)) {
        ('display_name', final String name) => _checkName(name),
        ('default_currency', final String code) when _currency.hasMatch(code) =>
          code,
        ('locale', null) => null,
        ('locale', final String code)
            when code.length <= 35 && _locale.hasMatch(code) =>
          code,
        _ => throw _invalid,
      },
  };

  static String _checkName(String typed) {
    final name = typed.replaceAll(RegExp(r'^ +| +$'), '');
    final length = name.runes.length;
    if (length < 1 || length > 50 || _notAllowed.hasMatch(name)) throw _invalid;
    return name;
  }
}

/// The connection of one app to a [FakeSyncServer].
class FakeSyncApi implements SyncApi {
  FakeSyncApi._(this._server, this._ownerId) : signedIn = _ownerId;

  final FakeSyncServer _server;
  final String _ownerId;

  /// Who is signed in on this device. It can change at any moment, for example in another tab.
  String? signedIn;

  @override
  Future<SyncOverview> overview() async =>
      SyncOverview.fromJson(await _call(() => _server._overview(_ownerId)));

  @override
  Future<SyncAnswer> save(SyncRequest request) async => SyncAnswer.fromJson(
    await _call(
      () => _server._save(
        _ownerId,
        SyncRequest(
          function: request.function,
          opId: request.opId,
          deviceId: request.deviceId,
          seq: request.seq,
          payload: _read(jsonEncode(request.payload)),
        ),
      ),
    ),
  );

  /// The real server refuses these texts while it reads the request, before any function sees it.
  static Json _read(String body) => jsonDecode(
    body,
    reviver: (_, value) {
      if (value is! String) return value;
      if (value.runes.any((c) => c >= 0xD800 && c <= 0xDFFF)) {
        throw SyncFailure.ofServer('PGRST102', 'Invalid JSON');
      }
      if (value.contains('\u0000')) {
        throw SyncFailure.ofServer('22P05', 'Not a text');
      }
      return value;
    },
  ) as Json;

  Future<Object?> _call(Json Function() function) async {
    _checkOwner();
    await _server.answer; // The way to the server and back.
    try {
      if (_server.problem case final problem?) {
        throw SyncFailure(problem, 'test');
      }
      return jsonDecode(jsonEncode(function()));
    } finally {
      await null;
      _checkOwner();
    }
  }

  void _checkOwner() {
    if (signedIn != _ownerId) {
      throw const SyncFailure(SyncProblem.signInAgain, 'not_signed_in');
    }
  }
}
