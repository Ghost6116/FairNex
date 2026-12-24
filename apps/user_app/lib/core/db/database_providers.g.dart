// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The databases on this device. `main` puts in the real ones, tests some in the memory.

@ProviderFor(databaseStore)
final databaseStoreProvider = DatabaseStoreProvider._();

/// The databases on this device. `main` puts in the real ones, tests some in the memory.

final class DatabaseStoreProvider
    extends $FunctionalProvider<DatabaseStore, DatabaseStore, DatabaseStore>
    with $Provider<DatabaseStore> {
  /// The databases on this device. `main` puts in the real ones, tests some in the memory.
  DatabaseStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'databaseStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$databaseStoreHash();

  @$internal
  @override
  $ProviderElement<DatabaseStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  DatabaseStore create(Ref ref) {
    return databaseStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DatabaseStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DatabaseStore>(value),
    );
  }
}

String _$databaseStoreHash() => r'b3de2f98648cee37d1b9e56afa889440811a766c';

/// The database of the person who uses this device, or null when nobody does.
///
/// When the person changes, the old one is closed and every later query on it fails. So never keep it:
/// always `watch` this provider.

@ProviderFor(currentDatabase)
final currentDatabaseProvider = CurrentDatabaseProvider._();

/// The database of the person who uses this device, or null when nobody does.
///
/// When the person changes, the old one is closed and every later query on it fails. So never keep it:
/// always `watch` this provider.

final class CurrentDatabaseProvider
    extends $FunctionalProvider<AppDatabase?, AppDatabase?, AppDatabase?>
    with $Provider<AppDatabase?> {
  /// The database of the person who uses this device, or null when nobody does.
  ///
  /// When the person changes, the old one is closed and every later query on it fails. So never keep it:
  /// always `watch` this provider.
  CurrentDatabaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentDatabaseProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentDatabaseHash();

  @$internal
  @override
  $ProviderElement<AppDatabase?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppDatabase? create(Ref ref) {
    return currentDatabase(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppDatabase? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppDatabase?>(value),
    );
  }
}

String _$currentDatabaseHash() => r'c56998406438776c6426d334a447008f68a4258a';

/// Complete when the current database is open. An error means that the app cannot work on this device.

@ProviderFor(CurrentDatabaseReady)
final currentDatabaseReadyProvider = CurrentDatabaseReadyProvider._();

/// Complete when the current database is open. An error means that the app cannot work on this device.
final class CurrentDatabaseReadyProvider
    extends $AsyncNotifierProvider<CurrentDatabaseReady, void> {
  /// Complete when the current database is open. An error means that the app cannot work on this device.
  CurrentDatabaseReadyProvider._()
    : super(
        from: null,
        argument: null,
        retry: _never,
        name: r'currentDatabaseReadyProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentDatabaseReadyHash();

  @$internal
  @override
  CurrentDatabaseReady create() => CurrentDatabaseReady();
}

String _$currentDatabaseReadyHash() =>
    r'da81756ac7d97f0759adf45c438519d4067ae98f';

/// Complete when the current database is open. An error means that the app cannot work on this device.

abstract class _$CurrentDatabaseReady extends $AsyncNotifier<void> {
  FutureOr<void> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<void>, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<void>, void>,
              AsyncValue<void>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
