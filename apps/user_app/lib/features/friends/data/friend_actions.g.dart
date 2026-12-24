// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'friend_actions.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// For the person who uses this device. Null when nobody does, or while the database opens.

@ProviderFor(friendActions)
final friendActionsProvider = FriendActionsProvider._();

/// For the person who uses this device. Null when nobody does, or while the database opens.

final class FriendActionsProvider
    extends $FunctionalProvider<FriendActions?, FriendActions?, FriendActions?>
    with $Provider<FriendActions?> {
  /// For the person who uses this device. Null when nobody does, or while the database opens.
  FriendActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'friendActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$friendActionsHash();

  @$internal
  @override
  $ProviderElement<FriendActions?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FriendActions? create(Ref ref) {
    return friendActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FriendActions? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FriendActions?>(value),
    );
  }
}

String _$friendActionsHash() => r'c773e189c30473f1a4f8d82bb60d203244eb4124';
