// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'shown_sync_status.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The sync status for the screens. It is the same as [CurrentSyncStatus], except that a short run does not
/// flash up: the app looks for news often, and offline it tries again every few seconds.
///
/// What a person has just changed shows at once that it is on its way.

@ProviderFor(ShownSyncStatus)
final shownSyncStatusProvider = ShownSyncStatusProvider._();

/// The sync status for the screens. It is the same as [CurrentSyncStatus], except that a short run does not
/// flash up: the app looks for news often, and offline it tries again every few seconds.
///
/// What a person has just changed shows at once that it is on its way.
final class ShownSyncStatusProvider
    extends $NotifierProvider<ShownSyncStatus, SyncStatus> {
  /// The sync status for the screens. It is the same as [CurrentSyncStatus], except that a short run does not
  /// flash up: the app looks for news often, and offline it tries again every few seconds.
  ///
  /// What a person has just changed shows at once that it is on its way.
  ShownSyncStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'shownSyncStatusProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$shownSyncStatusHash();

  @$internal
  @override
  ShownSyncStatus create() => ShownSyncStatus();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncStatus value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncStatus>(value),
    );
  }
}

String _$shownSyncStatusHash() => r'05a119dc81c23a1931f097e79bfb7c478992025f';

/// The sync status for the screens. It is the same as [CurrentSyncStatus], except that a short run does not
/// flash up: the app looks for news often, and offline it tries again every few seconds.
///
/// What a person has just changed shows at once that it is on its way.

abstract class _$ShownSyncStatus extends $Notifier<SyncStatus> {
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

/// How many full minutes the last sync is ago. It counts on by itself. Null: there was none since the app was
/// started.

@ProviderFor(minutesSinceLastSync)
final minutesSinceLastSyncProvider = MinutesSinceLastSyncProvider._();

/// How many full minutes the last sync is ago. It counts on by itself. Null: there was none since the app was
/// started.

final class MinutesSinceLastSyncProvider
    extends $FunctionalProvider<int?, int?, int?>
    with $Provider<int?> {
  /// How many full minutes the last sync is ago. It counts on by itself. Null: there was none since the app was
  /// started.
  MinutesSinceLastSyncProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'minutesSinceLastSyncProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$minutesSinceLastSyncHash();

  @$internal
  @override
  $ProviderElement<int?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  int? create(Ref ref) {
    return minutesSinceLastSync(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int?>(value),
    );
  }
}

String _$minutesSinceLastSyncHash() =>
    r'5341dfdc25af86d9a5a70f850f54b29aa8d3369a';

/// Tells the time. Tests put in a clock of their own.

@ProviderFor(clock)
final clockProvider = ClockProvider._();

/// Tells the time. Tests put in a clock of their own.

final class ClockProvider
    extends
        $FunctionalProvider<
          DateTime Function(),
          DateTime Function(),
          DateTime Function()
        >
    with $Provider<DateTime Function()> {
  /// Tells the time. Tests put in a clock of their own.
  ClockProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clockProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clockHash();

  @$internal
  @override
  $ProviderElement<DateTime Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DateTime Function() create(Ref ref) {
    return clock(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DateTime Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DateTime Function()>(value),
    );
  }
}

String _$clockHash() => r'3b571c5a0c08b7391c0eed04391003191bab6ccf';
