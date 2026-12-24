// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'group_actions.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// For the person who uses this device. Null when nobody does, or while the database opens.

@ProviderFor(groupActions)
final groupActionsProvider = GroupActionsProvider._();

/// For the person who uses this device. Null when nobody does, or while the database opens.

final class GroupActionsProvider
    extends $FunctionalProvider<GroupActions?, GroupActions?, GroupActions?>
    with $Provider<GroupActions?> {
  /// For the person who uses this device. Null when nobody does, or while the database opens.
  GroupActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'groupActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$groupActionsHash();

  @$internal
  @override
  $ProviderElement<GroupActions?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  GroupActions? create(Ref ref) {
    return groupActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GroupActions? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GroupActions?>(value),
    );
  }
}

String _$groupActionsHash() => r'768b0aaf4b4437b85d73eee5ad0ce22ac77f51b5';
