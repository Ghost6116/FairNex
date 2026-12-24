// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sign_out.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The way from "Sign out" to the welcome page: first [prepare], then [signOut] or [cancel].
///
/// It outlives the dialog. That one is gone as soon as nobody is signed in, but the answer of the server
/// comes later. In a browser, another tab can change the person at any moment. Then everything starts again:
/// a question and an answer count only for the person who was asked.

@ProviderFor(SignOut)
final signOutProvider = SignOutProvider._();

/// The way from "Sign out" to the welcome page: first [prepare], then [signOut] or [cancel].
///
/// It outlives the dialog. That one is gone as soon as nobody is signed in, but the answer of the server
/// comes later. In a browser, another tab can change the person at any moment. Then everything starts again:
/// a question and an answer count only for the person who was asked.
final class SignOutProvider extends $NotifierProvider<SignOut, SignOutState> {
  /// The way from "Sign out" to the welcome page: first [prepare], then [signOut] or [cancel].
  ///
  /// It outlives the dialog. That one is gone as soon as nobody is signed in, but the answer of the server
  /// comes later. In a browser, another tab can change the person at any moment. Then everything starts again:
  /// a question and an answer count only for the person who was asked.
  SignOutProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'signOutProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$signOutHash();

  @$internal
  @override
  SignOut create() => SignOut();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SignOutState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SignOutState>(value),
    );
  }
}

String _$signOutHash() => r'7eea2392f58fe7f06e16ca51eb564828e5c9950f';

/// The way from "Sign out" to the welcome page: first [prepare], then [signOut] or [cancel].
///
/// It outlives the dialog. That one is gone as soon as nobody is signed in, but the answer of the server
/// comes later. In a browser, another tab can change the person at any moment. Then everything starts again:
/// a question and an answer count only for the person who was asked.

abstract class _$SignOut extends $Notifier<SignOutState> {
  SignOutState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SignOutState, SignOutState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SignOutState, SignOutState>,
              SignOutState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
