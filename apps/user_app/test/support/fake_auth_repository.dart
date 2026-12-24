import 'dart:async';

import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';

/// A sign-in without a server: every code is right.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository([this._current = const SignedOut()]);

  AccountState _current;
  final _changes = StreamController<AccountState>.broadcast();

  /// The calls so far, for example `requestCode mara@example.com`.
  final calls = <String>[];

  /// When set, every call fails with it.
  SignInFailure? failure;

  /// When set, every call waits for it, like for a slow server.
  Future<void>? answer;

  @override
  AccountState get current => _current;

  set current(AccountState account) {
    _current = account;
    _changes.add(account);
  }

  @override
  Stream<AccountState> watch() => _changes.stream;

  LeftoverData _leftover = LeftoverData.none;
  final _leftoverChanges = StreamController<LeftoverData>.broadcast();

  @override
  LeftoverData get leftover => _leftover;

  set leftover(LeftoverData leftover) {
    _leftover = leftover;
    _leftoverChanges.add(leftover);
  }

  @override
  Stream<LeftoverData> watchLeftover() => _leftoverChanges.stream;

  @override
  String? email;

  @override
  Future<void> requestCode(String email) => _call('requestCode $email');

  var _signIn = 0;

  @override
  void cancelSignIn() => _signIn++;

  @override
  Future<void> confirmCode({
    required String email,
    required String code,
  }) async {
    final signIn = ++_signIn;
    await _call('confirmCode $email $code');
    if (signIn != _signIn) throw const SignInFailure(SignInProblem.unknown);
    this.email = email;
    current = const SignedIn('fake-user', canSync: true);
  }

  @override
  Future<void> signOut({bool everywhere = false}) async {
    // Like the real one: when the server does not confirm "everywhere", this device is signed out all
    // the same.
    if (!everywhere) await _call('signOut');
    email = null;
    current = const SignedOut();
    if (everywhere) await _call('signOut everywhere');
  }

  Future<void> _call(String call) async {
    calls.add(call);
    await answer;
    if (failure case final failure?) throw failure;
  }
}
