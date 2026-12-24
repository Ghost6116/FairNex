// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'lost_sign_in.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether somebody is signed in on this device, but has to sign in again before anything is sent or loaded:
/// the saved sign-in is lost, or the server does not accept it any more. Their data stays open meanwhile.

@ProviderFor(LostSignIn)
final lostSignInProvider = LostSignInProvider._();

/// Whether somebody is signed in on this device, but has to sign in again before anything is sent or loaded:
/// the saved sign-in is lost, or the server does not accept it any more. Their data stays open meanwhile.
final class LostSignInProvider extends $NotifierProvider<LostSignIn, bool> {
  /// Whether somebody is signed in on this device, but has to sign in again before anything is sent or loaded:
  /// the saved sign-in is lost, or the server does not accept it any more. Their data stays open meanwhile.
  LostSignInProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lostSignInProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lostSignInHash();

  @$internal
  @override
  LostSignIn create() => LostSignIn();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$lostSignInHash() => r'69cad47ab26ae166b608fceffbcbf676734fdec3';

/// Whether somebody is signed in on this device, but has to sign in again before anything is sent or loaded:
/// the saved sign-in is lost, or the server does not accept it any more. Their data stays open meanwhile.

abstract class _$LostSignIn extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
