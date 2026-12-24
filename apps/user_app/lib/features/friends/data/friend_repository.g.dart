// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'friend_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The friends of the person who uses this device. Null when nobody does.

@ProviderFor(friendRepository)
final friendRepositoryProvider = FriendRepositoryProvider._();

/// The friends of the person who uses this device. Null when nobody does.

final class FriendRepositoryProvider
    extends
        $FunctionalProvider<
          FriendRepository?,
          FriendRepository?,
          FriendRepository?
        >
    with $Provider<FriendRepository?> {
  /// The friends of the person who uses this device. Null when nobody does.
  FriendRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'friendRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$friendRepositoryHash();

  @$internal
  @override
  $ProviderElement<FriendRepository?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  FriendRepository? create(Ref ref) {
    return friendRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FriendRepository? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FriendRepository?>(value),
    );
  }
}

String _$friendRepositoryHash() => r'ef5b0c16b1b2ead8e33868fb92a8fe7ffd7ae52f';
