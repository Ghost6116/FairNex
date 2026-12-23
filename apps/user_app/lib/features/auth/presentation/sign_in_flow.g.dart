// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sign_in_flow.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// What the steps of the sign-in share.
///
/// It lives only in the memory and only while a sign-in page is open. The email address must not get
/// into an address of the app, a log or a storage.

@ProviderFor(SignInFlow)
final signInFlowProvider = SignInFlowProvider._();

/// What the steps of the sign-in share.
///
/// It lives only in the memory and only while a sign-in page is open. The email address must not get
/// into an address of the app, a log or a storage.
final class SignInFlowProvider extends $NotifierProvider<SignInFlow, SentCode> {
  /// What the steps of the sign-in share.
  ///
  /// It lives only in the memory and only while a sign-in page is open. The email address must not get
  /// into an address of the app, a log or a storage.
  SignInFlowProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'signInFlowProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$signInFlowHash();

  @$internal
  @override
  SignInFlow create() => SignInFlow();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SentCode value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SentCode>(value),
    );
  }
}

String _$signInFlowHash() => r'0def9968e3e8f1693616d401d98d9499c6b52b59';

/// What the steps of the sign-in share.
///
/// It lives only in the memory and only while a sign-in page is open. The email address must not get
/// into an address of the app, a log or a storage.

abstract class _$SignInFlow extends $Notifier<SentCode> {
  SentCode build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SentCode, SentCode>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SentCode, SentCode>,
              SentCode,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
