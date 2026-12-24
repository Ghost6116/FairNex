import 'dart:io';

import 'package:expense_core/expense_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the server accepts the same currencies as the app', () {
    final migration = File(
      '../../supabase/migrations/20261223180000_currencies.sql',
    ).readAsStringSync();
    final list = RegExp(
      r'insert into private\.currencies \(code\) values([^;]*);',
    ).firstMatch(migration)!.group(1)!;
    final codes = [
      for (final match in RegExp(r"\('([A-Z]{3})'\)").allMatches(list))
        match.group(1)!,
    ];

    expect(codes, hasLength(155));
    expect(codes.toSet(), currencyExponents.keys.toSet());
  });
}
