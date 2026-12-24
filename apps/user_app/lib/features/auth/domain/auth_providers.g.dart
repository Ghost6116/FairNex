// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Signs people in and out. `main` puts in the real one, tests a fake.

@ProviderFor(authRepository)
final authRepositoryProvider = AuthRepositoryProvider._();

/// Signs people in and out. `main` puts in the real one, tests a fake.

final class AuthRepositoryProvider
    extends $FunctionalProvider<AuthRepository, AuthRepository, AuthRepository>
    with $Provider<AuthRepository> {
  /// Signs people in and out. `main` puts in the real one, tests a fake.
  AuthRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authRepositoryHash();

  @$internal
  @override
  $ProviderElement<AuthRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AuthRepository create(Ref ref) {
    return authRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AuthRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AuthRepository>(value),
    );
  }
}

String _$authRepositoryHash() => r'950e0229998e78410a20dc801ebcd77f58ab7fe4';

/// Who uses this device.

@ProviderFor(CurrentAccount)
final currentAccountProvider = CurrentAccountProvider._();

/// Who uses this device.
final class CurrentAccountProvider
    extends $NotifierProvider<CurrentAccount, AccountState> {
  /// Who uses this device.
  CurrentAccountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentAccountProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentAccountHash();

  @$internal
  @override
  CurrentAccount create() => CurrentAccount();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AccountState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AccountState>(value),
    );
  }
}

String _$currentAccountHash() => r'b69850cb1989cfe993df628bdbb22d60c25106c8';

/// Who uses this device.

abstract class _$CurrentAccount extends $Notifier<AccountState> {
  AccountState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AccountState, AccountState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AccountState, AccountState>,
              AccountState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The email address of the person who is signed in. Null when it is not known, for example because the saved
/// sign-in is lost.

@ProviderFor(currentEmail)
final currentEmailProvider = CurrentEmailProvider._();

/// The email address of the person who is signed in. Null when it is not known, for example because the saved
/// sign-in is lost.

final class CurrentEmailProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// The email address of the person who is signed in. Null when it is not known, for example because the saved
  /// sign-in is lost.
  CurrentEmailProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentEmailProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentEmailHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return currentEmail(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$currentEmailHash() => r'd11a4c7cb7907a12f7cc7f71c182aea882708a52';

/// What this device still has of somebody who has signed out. The welcome page says what to do about it.

@ProviderFor(CurrentLeftover)
final currentLeftoverProvider = CurrentLeftoverProvider._();

/// What this device still has of somebody who has signed out. The welcome page says what to do about it.
final class CurrentLeftoverProvider
    extends $NotifierProvider<CurrentLeftover, LeftoverData> {
  /// What this device still has of somebody who has signed out. The welcome page says what to do about it.
  CurrentLeftoverProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentLeftoverProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentLeftoverHash();

  @$internal
  @override
  CurrentLeftover create() => CurrentLeftover();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LeftoverData value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LeftoverData>(value),
    );
  }
}

String _$currentLeftoverHash() => r'72ad3913f4e0f12de258f64a2210a25ef4da6056';

/// What this device still has of somebody who has signed out. The welcome page says what to do about it.

abstract class _$CurrentLeftover extends $Notifier<LeftoverData> {
  LeftoverData build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<LeftoverData, LeftoverData>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<LeftoverData, LeftoverData>,
              LeftoverData,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
