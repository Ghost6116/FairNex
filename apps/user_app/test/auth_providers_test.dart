import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';

import 'support/fake_auth_repository.dart';

void main() {
  test('the account follows the repository', () async {
    final auth = FakeAuthRepository();
    final container = ProviderContainer.test(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
    );
    final seen = <AccountState>[];
    container.listen(
      currentAccountProvider,
      (_, account) => seen.add(account),
      fireImmediately: true,
    );

    await auth.confirmCode(email: 'ana@example.com', code: '12345678');
    await pumpEventQueue();
    auth.current = const SignedOut(endedByServer: true);
    await pumpEventQueue();

    expect(seen, const [
      SignedOut(),
      SignedIn('fake-user', canSync: true),
      SignedOut(endedByServer: true),
    ]);
  });

  test('what is left on the device follows the repository', () async {
    final auth = FakeAuthRepository()..leftover = LeftoverData.notDeleted;
    final container = ProviderContainer.test(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
    );
    final seen = <LeftoverData>[];
    container.listen(
      currentLeftoverProvider,
      (_, leftover) => seen.add(leftover),
      fireImmediately: true,
    );

    auth.leftover = LeftoverData.inUse;
    await pumpEventQueue();
    auth.leftover = LeftoverData.none;
    await pumpEventQueue();

    expect(seen, const [
      LeftoverData.notDeleted,
      LeftoverData.inUse,
      LeftoverData.none,
    ]);
  });

  test('without a repository the mistake is clear', () {
    final container = ProviderContainer.test();

    expect(
      () => container.read(currentAccountProvider),
      throwsA(
        predicate(
          (error) => '$error'.contains('Override authRepositoryProvider'),
        ),
      ),
    );
  });

  test('two states are equal when nothing differs for the app', () {
    expect(const SignedOut(), isNot(const SignedOut(endedByServer: true)));
    expect(
      const SignedIn('ana', canSync: true),
      isNot(const SignedIn('ana', canSync: false)),
    );
    expect(
      const SignedIn('ana', canSync: true),
      isNot(const SignedIn('ben', canSync: true)),
    );
  });
}
