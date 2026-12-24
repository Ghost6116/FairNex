// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'expense_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The expenses of the person who uses this device. Null when nobody does.

@ProviderFor(expenseRepository)
final expenseRepositoryProvider = ExpenseRepositoryProvider._();

/// The expenses of the person who uses this device. Null when nobody does.

final class ExpenseRepositoryProvider
    extends
        $FunctionalProvider<
          ExpenseRepository?,
          ExpenseRepository?,
          ExpenseRepository?
        >
    with $Provider<ExpenseRepository?> {
  /// The expenses of the person who uses this device. Null when nobody does.
  ExpenseRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'expenseRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$expenseRepositoryHash();

  @$internal
  @override
  $ProviderElement<ExpenseRepository?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ExpenseRepository? create(Ref ref) {
    return expenseRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ExpenseRepository? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ExpenseRepository?>(value),
    );
  }
}

String _$expenseRepositoryHash() => r'44c11b7092d1ee96b27b88865e2e06130b0cf42d';
