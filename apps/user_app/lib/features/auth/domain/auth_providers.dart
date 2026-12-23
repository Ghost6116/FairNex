import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';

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
