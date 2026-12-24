import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';

part 'sign_out.g.dart';

/// How far a sign-out is.
sealed class SignOutState {
  const SignOutState();

  /// Whether the person has to wait. The dialog cannot be closed then, and its buttons do nothing.
  bool get isBusy => false;
}

/// Nobody is signing out.
final class SignOutIdle extends SignOutState {
  const SignOutIdle();
}

/// The changes that wait are being sent.
final class SignOutSending extends SignOutState {
  const SignOutSending();

  @override
  bool get isBusy => true;
}

/// The server has everything, so the person loses nothing.
final class SignOutNothingLeft extends SignOutState {
  const SignOutNothingLeft();
}

/// The server does not have everything. A sign-out loses these changes.
@immutable
final class SignOutChangesLeft extends SignOutState {
  const SignOutChangesLeft({required this.waiting, required this.rejected});

  /// How many could not be sent yet.
  final int waiting;

  /// How many the server does not accept.
  final int rejected;

  @override
  bool operator ==(Object other) =>
      other is SignOutChangesLeft &&
      other.waiting == waiting &&
      other.rejected == rejected;

  @override
  int get hashCode => Object.hash(waiting, rejected);
}

/// Nobody can say whether the server has everything, because the changes on this device cannot be read. A
/// sign-out may lose some.
final class SignOutUncounted extends SignOutState {
  const SignOutUncounted();
}

/// This device is being signed out. The welcome page is already open while the server is asked.
final class SignOutRunning extends SignOutState {
  const SignOutRunning();

  @override
  bool get isBusy => true;
}

/// This device is signed out, but the server did not confirm that the others are too.
final class SignOutOthersStay extends SignOutState {
  const SignOutOthersStay();
}

/// It did not work, and the person is still signed in.
final class SignOutFailed extends SignOutState {
  const SignOutFailed();
}

/// The way from "Sign out" to the welcome page: first [prepare], then [signOut] or [cancel].
///
/// It outlives the dialog. That one is gone as soon as nobody is signed in, but the answer of the server
/// comes later. In a browser, another tab can change the person at any moment. Then everything starts again:
/// a question and an answer count only for the person who was asked.
@Riverpod(keepAlive: true)
class SignOut extends _$SignOut {
  /// Rises with every step. Whatever an older step brings back does not count any more.
  var _step = 0;

  @override
  SignOutState build() {
    ref
      ..listen(currentAccountProvider.select((account) => account.userId), (
        _,
        userId,
      ) {
        // This sign-out itself, and what the welcome page says about it.
        final isExpected =
            userId == null &&
            (state is SignOutRunning || state is SignOutOthersStay);
        if (isExpected) return;
        _step++;
        state = const SignOutIdle();
      })
      // While the question is open, a change can still arrive, for example from another tab, or a slow one
      // reaches the server after all.
      ..listen(currentSyncStatusProvider.select((status) => status.unsent), (
        _,
        unsent,
      ) {
        if (state case SignOutNothingLeft() || SignOutChangesLeft()) {
          _ask(unsent);
        }
      });
    return const SignOutIdle();
  }

  /// Sends what waits, and then says what a sign-out would lose.
  Future<void> prepare() async {
    if (state.isBusy) return;
    final step = ++_step;
    state = const SignOutSending();
    UnsentChanges? unsent;
    try {
      // There is no sync before that.
      await ref.read(currentDatabaseReadyProvider.future);
      unsent = await ref.read(syncRunnerProvider)?.sendAll();
    } catch (error, stackTrace) {
      // Signed out meanwhile, for example in another tab. That closes the database.
      if (step != _step) return;
      logProblem(
        'The changes that wait could not be counted',
        code: '${error.runtimeType}',
        stackTrace: stackTrace,
      );
    }
    if (step != _step) return;
    if (unsent == null) {
      state = const SignOutUncounted();
    } else {
      _ask(unsent);
    }
  }

  /// "Stay signed in". Does nothing when there is no question to answer.
  void cancel() {
    if (_isAsking || state is SignOutFailed) state = const SignOutIdle();
  }

  /// "Sign out" as the answer to the question of [prepare]: signs this device out, or with [everywhere] all
  /// devices. Without a question it does nothing.
  Future<void> signOut({bool everywhere = false}) async {
    if (_isAsking) await _signOut(everywhere: everywhere);
  }

  /// Signs this device out without a question. Only for pages that say themselves what is lost, or on which
  /// there is nothing to lose.
  Future<void> signOutAtOnce() async {
    if (!state.isBusy) await _signOut(everywhere: false);
  }

  bool get _isAsking => switch (state) {
    SignOutNothingLeft() || SignOutChangesLeft() || SignOutUncounted() => true,
    _ => false,
  };

  Future<void> _signOut({required bool everywhere}) async {
    final step = ++_step;
    state = const SignOutRunning();
    SignOutState result = const SignOutIdle();
    try {
      await ref.read(authRepositoryProvider).signOut(everywhere: everywhere);
    } on SignInFailure {
      result = ref.read(currentAccountProvider) is SignedOut
          ? const SignOutOthersStay()
          : const SignOutFailed();
    }
    // Whoever has signed in meanwhile is not interested.
    if (step == _step) state = result;
  }

  void _ask(UnsentChanges unsent) => state = unsent == (waiting: 0, rejected: 0)
      ? const SignOutNothingLeft()
      : SignOutChangesLeft(waiting: unsent.waiting, rejected: unsent.rejected);
}
