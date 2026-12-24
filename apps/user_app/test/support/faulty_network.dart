import 'dart:async';
import 'dart:math';

import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';

/// A bad connection to a server: it loses requests and answers, holds them back, repeats them and changes
/// their order. The same [Random] always does the same.
class FaultyNetwork implements SyncApi {
  FaultyNetwork(this._server, this._random);

  final SyncApi _server;
  final Random _random;

  /// Without a connection nothing arrives.
  bool isOff = false;

  /// From here on it works like a good one. What is still on the way arrives all the same.
  bool isHealed = false;

  /// What happened so far, to see that a test meets every kind of fault.
  static final faults = <String, int>{};

  /// How long an app waits for an answer.
  static const _limit = Duration(seconds: 20);
  static const _noAnswer = SyncFailure(SyncProblem.offline, 'no_answer');

  @override
  Future<SyncOverview> overview() => _pass(_server.overview);

  @override
  Future<SyncPage?> group(String groupId, {required int after}) =>
      _pass(() => _server.group(groupId, after: after));

  @override
  Future<SyncAnswer> save(SyncRequest request) =>
      _pass(() => _server.save(request));

  Future<T> _pass<T>(Future<T> Function() request) async {
    if (isHealed) return request();
    if (isOff) {
      await _wait(const Duration(seconds: 1));
      throw _noAnswer;
    }
    await _wait(const Duration(seconds: 8));
    switch (_random.nextInt(8)) {
      case 0:
        _count('request lost');
        await Future<void>.delayed(_limit);
        throw _noAnswer;
      case 1:
        _count('answer lost');
        await request();
        await Future<void>.delayed(_limit);
        throw _noAnswer;
      case 2:
        _count('request late');
        _arriveLater(request);
        await Future<void>.delayed(_limit);
        throw _noAnswer;
      case 3:
        _count('request repeated');
        _arriveLater(request);
      case 4:
        _count('server trouble');
        throw const SyncFailure(SyncProblem.later, '503');
    }
    final answer = await request();
    await _wait(const Duration(seconds: 8));
    return answer;
  }

  /// Nobody waits for the answer to this one any more.
  void _arriveLater<T>(Future<T> Function() request) {
    final delay = _limit + Duration(seconds: _random.nextInt(300));
    unawaited(
      Future<void>.delayed(delay, () async {
        try {
          await request();
        } on SyncFailure {
          // Nobody hears of it.
        }
      }),
    );
  }

  Future<void> _wait(Duration longest) =>
      Future.delayed(longest * _random.nextDouble());

  static void _count(String fault) => faults[fault] = (faults[fault] ?? 0) + 1;
}
