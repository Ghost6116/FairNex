import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/lost_sign_in.dart';

import 'support/fake_auth_repository.dart';
import 'support/fake_sync_status.dart';

void main() {
  late FakeSyncStatus sync;

  ProviderContainer start(FakeAuthRepository auth) {
    sync = FakeSyncStatus(const SyncStatus());
    return ProviderContainer.test(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          currentSyncStatusProvider.overrideWith(() => sync),
          syncRunnerProvider.overrideWithValue(null),
        ],
      )
      ..listen(currentSyncStatusProvider, (_, _) {})
      ..listen(lostSignInProvider, (_, _) {});
  }

  test('the server refuses somebody whose sign-in is still saved', () {
    final app = start(FakeAuthRepository(const SignedIn('ana', canSync: true)));

    for (final (phase, isLost) in const [
      (SyncPhase.syncing, false),
      (SyncPhase.signInAgain, true),
      // The app tries again. That alone changes nothing.
      (SyncPhase.syncing, true),
      (SyncPhase.offline, true),
      (SyncPhase.signInAgain, true),
      (SyncPhase.syncing, true),
      (SyncPhase.upToDate, false),
      (SyncPhase.offline, false),
    ]) {
      sync.show(SyncStatus(phase: phase));
      expect(app.read(lostSignInProvider), isLost, reason: '$phase');
    }
  });

  test('a new sign-in counts until the server refuses it too', () {
    final app = start(FakeAuthRepository(const SignedIn('ana', canSync: true)));
    sync.show(const SyncStatus(phase: SyncPhase.signInAgain));

    app.read(lostSignInProvider.notifier).renewed();
    expect(app.read(lostSignInProvider), isFalse);
    sync.show(const SyncStatus());
    expect(app.read(lostSignInProvider), isFalse);
    sync.show(const SyncStatus(phase: SyncPhase.signInAgain));
    expect(app.read(lostSignInProvider), isTrue);
  });

  test('a sign-in that is not saved any more is lost, whatever the sync says, '
      'until the next one', () async {
    final auth = FakeAuthRepository(const SignedIn('ana', canSync: false));
    final app = start(auth);

    for (final phase in SyncPhase.values) {
      sync.show(SyncStatus(phase: phase));
      expect(app.read(lostSignInProvider), isTrue, reason: '$phase');
    }
    auth.current = const SignedIn('ana', canSync: true);
    await pumpEventQueue();
    expect(app.read(lostSignInProvider), isFalse);
  });

  test('nobody who is signed out has lost a sign-in', () {
    final app = start(FakeAuthRepository());
    sync.show(const SyncStatus(phase: SyncPhase.signInAgain));

    expect(app.read(lostSignInProvider), isFalse);
  });
}
