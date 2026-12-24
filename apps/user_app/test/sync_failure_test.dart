import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';

void main() {
  test('every code leads to the right next step', () {
    const problems = {
      SyncProblem.signInAgain: [
        '42501', '401', 'PT401', 'PGRST300', 'PGRST301', 'PGRST303', //
      ],
      SyncProblem.later: [
        '408',
        '429',
        'PT429',
        '500',
        '503',
        '540',
        '40001',
        '40P01',
        '53300', //
        '57014', 'PGRST000', 'PGRST003',
        'PGRST106', 'PGRST202', 'PT500', 'PT503', //
      ],
      SyncProblem.rejected: [
        'PT403', 'PT404', 'PT409', 'PT422', '22P02', '23505', '23514', //
      ],
      SyncProblem.unknown: [
        '400',
        '403',
        '404',
        '42883',
        'P0001',
        'XX000',
        '', //
      ],
      SyncProblem.offline: ['200', '302'],
    };

    for (final MapEntry(key: problem, value: codes) in problems.entries) {
      for (final code in codes) {
        expect(
          SyncFailure.ofServer(code, 'some_key').problem,
          problem,
          reason: code,
        );
      }
    }
  });

  test('a disabled account is not the same as other refusals', () {
    SyncProblem problemOf(String key) =>
        SyncFailure.ofServer('PT403', key).problem;

    expect(problemOf('account_disabled'), SyncProblem.accountDisabled);
    expect(problemOf('not_a_member'), SyncProblem.rejected);
  });

  test('keeps the key of our server, but never the text of an error', () {
    String codeOf(String code, String message) =>
        SyncFailure.ofServer(code, message).code;

    expect(codeOf('PT409', 'member_left'), 'member_left');
    expect(codeOf('PT422', 'Dinner with Ben'), 'PT422');
    expect(codeOf('23514', 'dinner'), '23514');
    expect(
      '${SyncFailure.ofServer('23514', 'Dinner with Ben')}',
      'SyncFailure(rejected, 23514)',
    );
  });

  test('an answer in another form is an unknown error', () {
    for (final json in <Object?>[
      null,
      'ok',
      const <Object?>[],
      const {'status': 'ok'},
      const {'status': 'maybe', 'rev': null},
      const {'status': 'ok', 'rev': '7'},
    ]) {
      expect(
        () => SyncAnswer.fromJson(json),
        throwsA(isA<SyncFailure>()),
        reason: '$json',
      );
    }
    for (final json in <Object?>[
      null,
      const {'epoch': 1, 'me': null},
      const {..._emptyLists, 'epoch': 1},
      const {..._emptyLists, 'epoch': null, 'me': null},
      const {..._emptyLists, 'epoch': 1, 'me': 'ana'},
    ]) {
      expect(
        () => SyncOverview.fromJson(json),
        throwsA(isA<SyncFailure>()),
        reason: '$json',
      );
    }
  });

  test('reads all answers, and does not mind new parts', () {
    final gone = SyncAnswer.fromJson(const {
      'status': 'gone',
      'rev': 7,
      'x': 1,
    });
    expect((gone.result, gone.rev), (SyncResult.gone, 7));

    final overview = SyncOverview.fromJson(const {
      ..._emptyLists,
      'epoch': 2,
      'me': null,
      'x': 1,
    });
    expect((overview.epoch, overview.me), (2, null));

    final page = SyncPage.fromJson(const {
      'group': {'id': 'trip', 'rev': 3, 'x': 1},
      'members': <Object?>[],
      'expenses': <Object?>[],
      'settlements': <Object?>[],
      'next_after': 3,
      'has_more': false,
      'x': 1,
    }, after: 0);
    expect((page.nextAfter, page.hasMore), (3, false));
  });
}

const _emptyLists = {
  'groups': <Object?>[],
  'friends': <Object?>[],
  'outgoing_requests': <Object?>[],
  'incoming_requests': <Object?>[],
};
