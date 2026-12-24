// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The connection to the server for the person with the id [userId]. Tests put in a fake server.

@ProviderFor(syncApi)
final syncApiProvider = SyncApiFamily._();

/// The connection to the server for the person with the id [userId]. Tests put in a fake server.

final class SyncApiProvider
    extends $FunctionalProvider<SyncApi, SyncApi, SyncApi>
    with $Provider<SyncApi> {
  /// The connection to the server for the person with the id [userId]. Tests put in a fake server.
  SyncApiProvider._({
    required SyncApiFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'syncApiProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$syncApiHash();

  @override
  String toString() {
    return r'syncApiProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<SyncApi> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SyncApi create(Ref ref) {
    final argument = this.argument as String;
    return syncApi(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncApi value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncApi>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SyncApiProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$syncApiHash() => r'fb3ea3a6b33cfd56b0d4c16ae6c9ed4a0667eb88';

/// The connection to the server for the person with the id [userId]. Tests put in a fake server.

final class SyncApiFamily extends $Family
    with $FunctionalFamilyOverride<SyncApi, String> {
  SyncApiFamily._()
    : super(
        retry: null,
        name: r'syncApiProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// The connection to the server for the person with the id [userId]. Tests put in a fake server.

  SyncApiProvider call(String userId) =>
      SyncApiProvider._(argument: userId, from: this);

  @override
  String toString() => r'syncApiProvider';
}

/// The sync of the person who uses this device. Null while nobody does, or while the database opens.
///
/// Something has to listen to it all the time. `FairNexApp` does.

@ProviderFor(syncRunner)
final syncRunnerProvider = SyncRunnerProvider._();

/// The sync of the person who uses this device. Null while nobody does, or while the database opens.
///
/// Something has to listen to it all the time. `FairNexApp` does.

final class SyncRunnerProvider
    extends $FunctionalProvider<SyncRunner?, SyncRunner?, SyncRunner?>
    with $Provider<SyncRunner?> {
  /// The sync of the person who uses this device. Null while nobody does, or while the database opens.
  ///
  /// Something has to listen to it all the time. `FairNexApp` does.
  SyncRunnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncRunnerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncRunnerHash();

  @$internal
  @override
  $ProviderElement<SyncRunner?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SyncRunner? create(Ref ref) {
    return syncRunner(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncRunner? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncRunner?>(value),
    );
  }
}

String _$syncRunnerHash() => r'aa8754e846cb5b90b299baaa027409ebc65296da';

/// What the screens show about the sync.

@ProviderFor(CurrentSyncStatus)
final currentSyncStatusProvider = CurrentSyncStatusProvider._();

/// What the screens show about the sync.
final class CurrentSyncStatusProvider
    extends $NotifierProvider<CurrentSyncStatus, SyncStatus> {
  /// What the screens show about the sync.
  CurrentSyncStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentSyncStatusProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentSyncStatusHash();

  @$internal
  @override
  CurrentSyncStatus create() => CurrentSyncStatus();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncStatus value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncStatus>(value),
    );
  }
}

String _$currentSyncStatusHash() => r'57d8e0880f7cac0b3c7db73c3e67fe597c5fafaf';

/// What the screens show about the sync.

abstract class _$CurrentSyncStatus extends $Notifier<SyncStatus> {
  SyncStatus build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SyncStatus, SyncStatus>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SyncStatus, SyncStatus>,
              SyncStatus,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
