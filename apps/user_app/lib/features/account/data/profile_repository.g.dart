// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Saves the profile of the person who uses this device. Null when nobody does.

@ProviderFor(profileRepository)
final profileRepositoryProvider = ProfileRepositoryProvider._();

/// Saves the profile of the person who uses this device. Null when nobody does.

final class ProfileRepositoryProvider
    extends
        $FunctionalProvider<
          ProfileRepository?,
          ProfileRepository?,
          ProfileRepository?
        >
    with $Provider<ProfileRepository?> {
  /// Saves the profile of the person who uses this device. Null when nobody does.
  ProfileRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'profileRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$profileRepositoryHash();

  @$internal
  @override
  $ProviderElement<ProfileRepository?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ProfileRepository? create(Ref ref) {
    return profileRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProfileRepository? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProfileRepository?>(value),
    );
  }
}

String _$profileRepositoryHash() => r'823933806e8174933ebfadfa9e70aae6eaa5be84';

/// The profile of the person who uses this device. Null when nobody does, while it is read, or when this
/// device has never got it from the server.

@ProviderFor(CurrentProfile)
final currentProfileProvider = CurrentProfileProvider._();

/// The profile of the person who uses this device. Null when nobody does, while it is read, or when this
/// device has never got it from the server.
final class CurrentProfileProvider
    extends $NotifierProvider<CurrentProfile, Profile?> {
  /// The profile of the person who uses this device. Null when nobody does, while it is read, or when this
  /// device has never got it from the server.
  CurrentProfileProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentProfileProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentProfileHash();

  @$internal
  @override
  CurrentProfile create() => CurrentProfile();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Profile? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Profile?>(value),
    );
  }
}

String _$currentProfileHash() => r'4310d0e514c387cff5de940f153d41b1247016ab';

/// The profile of the person who uses this device. Null when nobody does, while it is read, or when this
/// device has never got it from the server.

abstract class _$CurrentProfile extends $Notifier<Profile?> {
  Profile? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Profile?, Profile?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Profile?, Profile?>,
              Profile?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Whether the person still has to fill in the profile.

@ProviderFor(profileSetup)
final profileSetupProvider = ProfileSetupProvider._();

/// Whether the person still has to fill in the profile.

final class ProfileSetupProvider
    extends $FunctionalProvider<ProfileSetup, ProfileSetup, ProfileSetup>
    with $Provider<ProfileSetup> {
  /// Whether the person still has to fill in the profile.
  ProfileSetupProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'profileSetupProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$profileSetupHash();

  @$internal
  @override
  $ProviderElement<ProfileSetup> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ProfileSetup create(Ref ref) {
    return profileSetup(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProfileSetup value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProfileSetup>(value),
    );
  }
}

String _$profileSetupHash() => r'1d5f5b41147f3038348bc0198866a5d15ac627de';
