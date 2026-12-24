import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';

part 'auth_providers.g.dart';

/// Signs people in and out. `main` puts in the real one, tests a fake.
@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) =>
    throw UnsupportedError('Override authRepositoryProvider at the start.');

/// Who uses this device.
@Riverpod(keepAlive: true)
class CurrentAccount extends _$CurrentAccount {
  @override
  AccountState build() {
    final repository = ref.watch(authRepositoryProvider);
    final changes = repository.watch().listen((account) => state = account);
    ref.onDispose(changes.cancel);
    return repository.current;
  }
}

/// The email address of the person who is signed in. Null when it is not known, for example because the saved
/// sign-in is lost.
@riverpod
String? currentEmail(Ref ref) {
  ref.watch(currentAccountProvider);
  return ref.watch(authRepositoryProvider).email;
}

/// What this device still has of somebody who has signed out. The welcome page says what to do about it.
@Riverpod(keepAlive: true)
class CurrentLeftover extends _$CurrentLeftover {
  @override
  LeftoverData build() {
    final repository = ref.watch(authRepositoryProvider);
    final changes = repository.watchLeftover().listen(
      (leftover) => state = leftover,
    );
    ref.onDispose(changes.cancel);
    return repository.leftover;
  }
}
