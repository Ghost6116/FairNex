import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

part 'lost_sign_in.g.dart';

/// Whether somebody is signed in on this device, but has to sign in again before anything is sent or loaded:
/// the saved sign-in is lost, or the server does not accept it any more. Their data stays open meanwhile.
@Riverpod(keepAlive: true)
class LostSignIn extends _$LostSignIn {
  @override
  bool build() {
    final account = ref.watch(currentAccountProvider);
    if (account is! SignedIn) return false;

    ref.listen(currentSyncStatusProvider.select((status) => status.phase), (
      _,
      phase,
    ) {
      state = switch (phase) {
        SyncPhase.signInAgain => true,
        // These say nothing about the sign-in. The next answer of the server does.
        SyncPhase.syncing || SyncPhase.offline => state,
        _ => !account.canSync,
      };
    });
    return !account.canSync;
  }

  /// The person has signed in again. When the saved sign-in was still there, nothing else would notice.
  void renewed() {
    if (!state) return;
    state = false;
    unawaited(ref.read(syncRunnerProvider)?.syncNow());
  }
}
