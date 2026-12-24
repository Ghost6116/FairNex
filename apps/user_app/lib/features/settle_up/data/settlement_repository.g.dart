// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'settlement_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The payments of the person who uses this device. Null when nobody does.

@ProviderFor(settlementRepository)
final settlementRepositoryProvider = SettlementRepositoryProvider._();

/// The payments of the person who uses this device. Null when nobody does.

final class SettlementRepositoryProvider
    extends
        $FunctionalProvider<
          SettlementRepository?,
          SettlementRepository?,
          SettlementRepository?
        >
    with $Provider<SettlementRepository?> {
  /// The payments of the person who uses this device. Null when nobody does.
  SettlementRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'settlementRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$settlementRepositoryHash();

  @$internal
  @override
  $ProviderElement<SettlementRepository?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SettlementRepository? create(Ref ref) {
    return settlementRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SettlementRepository? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SettlementRepository?>(value),
    );
  }
}

String _$settlementRepositoryHash() =>
    r'99ca8e5b4cca0718472cc429411f1b62d1cfddfc';
