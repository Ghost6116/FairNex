// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'currencies.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The currency of the country in the language setting of the device, for example of `en_IE`. Null when the
/// setting names only a language: then a guess would often be wrong.

@ProviderFor(deviceCurrency)
final deviceCurrencyProvider = DeviceCurrencyProvider._();

/// The currency of the country in the language setting of the device, for example of `en_IE`. Null when the
/// setting names only a language: then a guess would often be wrong.

final class DeviceCurrencyProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// The currency of the country in the language setting of the device, for example of `en_IE`. Null when the
  /// setting names only a language: then a guess would often be wrong.
  DeviceCurrencyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'deviceCurrencyProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$deviceCurrencyHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return deviceCurrency(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$deviceCurrencyHash() => r'e518917ae02041516860b0d6ed8dc728e2768cce';
