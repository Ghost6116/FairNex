// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'online_calls.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// For the person who uses this device. Null when nobody does, or while the database opens.

@ProviderFor(onlineCalls)
final onlineCallsProvider = OnlineCallsProvider._();

/// For the person who uses this device. Null when nobody does, or while the database opens.

final class OnlineCallsProvider
    extends $FunctionalProvider<OnlineCalls?, OnlineCalls?, OnlineCalls?>
    with $Provider<OnlineCalls?> {
  /// For the person who uses this device. Null when nobody does, or while the database opens.
  OnlineCallsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'onlineCallsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$onlineCallsHash();

  @$internal
  @override
  $ProviderElement<OnlineCalls?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  OnlineCalls? create(Ref ref) {
    return onlineCalls(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OnlineCalls? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OnlineCalls?>(value),
    );
  }
}

String _$onlineCallsHash() => r'17ec63974bdc50917307398c8f221628bbefc6dd';
