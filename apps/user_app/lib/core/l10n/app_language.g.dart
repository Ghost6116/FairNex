// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_language.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Where the choice is saved. `main` puts in the real one, because reading it takes a moment and the app
/// must not start in the wrong language.

@ProviderFor(languageStore)
final languageStoreProvider = LanguageStoreProvider._();

/// Where the choice is saved. `main` puts in the real one, because reading it takes a moment and the app
/// must not start in the wrong language.

final class LanguageStoreProvider
    extends $FunctionalProvider<LanguageStore, LanguageStore, LanguageStore>
    with $Provider<LanguageStore> {
  /// Where the choice is saved. `main` puts in the real one, because reading it takes a moment and the app
  /// must not start in the wrong language.
  LanguageStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'languageStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$languageStoreHash();

  @$internal
  @override
  $ProviderElement<LanguageStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  LanguageStore create(Ref ref) {
    return languageStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LanguageStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LanguageStore>(value),
    );
  }
}

String _$languageStoreHash() => r'e12f727be659cf7b53920906f84bc112e0a3b9d0';

/// The language that the person has chosen. Null: the language of the device.
///
/// Each device has its own choice. The profile gets it too, but only for texts that the server writes.

@ProviderFor(AppLanguage)
final appLanguageProvider = AppLanguageProvider._();

/// The language that the person has chosen. Null: the language of the device.
///
/// Each device has its own choice. The profile gets it too, but only for texts that the server writes.
final class AppLanguageProvider
    extends $NotifierProvider<AppLanguage, Locale?> {
  /// The language that the person has chosen. Null: the language of the device.
  ///
  /// Each device has its own choice. The profile gets it too, but only for texts that the server writes.
  AppLanguageProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appLanguageProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appLanguageHash();

  @$internal
  @override
  AppLanguage create() => AppLanguage();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Locale? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Locale?>(value),
    );
  }
}

String _$appLanguageHash() => r'f4edc467530ff668f4931c89865a89237b1eeb0e';

/// The language that the person has chosen. Null: the language of the device.
///
/// Each device has its own choice. The profile gets it too, but only for texts that the server writes.

abstract class _$AppLanguage extends $Notifier<Locale?> {
  Locale? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Locale?, Locale?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Locale?, Locale?>,
              Locale?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
