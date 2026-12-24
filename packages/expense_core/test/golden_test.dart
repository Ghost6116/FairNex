import 'dart:convert';

import 'package:expense_core/expense_core.dart';
import 'package:test/test.dart';

import 'golden/read_text_vm.dart'
    if (dart.library.js_interop) 'golden/read_text_node.dart';

/// Compares lib/ with golden/splits.json, which another program wrote (golden/make_splits.mjs).
///
/// A phone and a browser must give the same cents. So this file runs on the Dart VM and as
/// JavaScript: `bash tool/check_web.sh`.
void main() {
  final golden =
      jsonDecode(readText('test/golden/splits.json')) as Map<String, Object?>;
  final members = _list<String>(golden['members']);
  final expenses = _list<Map<String, Object?>>(golden['expenses']);

  for (final method in SplitMethod.values) {
    test('${method.name}: every fixed expense gives the known result', () {
      final cases = expenses.where((e) => e['method'] == method.name).toList();
      expect(cases, hasLength(60));

      for (final expense in cases) {
        final result = computeSplit(
          expenseId: expense['id']! as String,
          total: _euro(expense['total']! as int),
          input: _input(method, expense, members),
        );

        expect(
          {
            for (final share in (result as ValidSplit).shares)
              share.memberId: share.owed.amountMinor,
          },
          _byMember(expense, 'owed', members),
          reason: '$expense',
        );
      }
    });
  }
}

SplitInput _input(
  SplitMethod method,
  Map<String, Object?> expense,
  List<String> members,
) {
  Map<String, int> typed() => _byMember(expense, 'typed', members);
  Map<String, Money> typedMoney() =>
      typed().map((memberId, amount) => MapEntry(memberId, _euro(amount)));
  return switch (method) {
    SplitMethod.equal => EqualSplit({
      for (final person in _list<int>(expense['people'])) members[person],
    }),
    SplitMethod.exact => ExactSplit(typedMoney()),
    SplitMethod.percent => PercentSplit(typed()),
    SplitMethod.shares => SharesSplit(typed()),
    SplitMethod.adjustment => AdjustmentSplit(typedMoney()),
    SplitMethod.itemized => ItemizedSplit([
      for (final item in _list<List<Object?>>(expense['items']))
        SplitItem(
          label: '',
          amount: _euro(item[0]! as int),
          memberIds: {
            for (final person in _list<int>(item[1])) members[person],
          },
        ),
    ]),
  };
}

Map<String, int> _byMember(
  Map<String, Object?> expense,
  String key,
  List<String> members,
) {
  final values = _list<int>(expense[key]);
  return {
    for (final (i, person) in _list<int>(expense['people']).indexed)
      members[person]: values[i],
  };
}

List<T> _list<T>(Object? json) => (json! as List<Object?>).cast<T>();

Money _euro(int amountMinor) => Money(amountMinor, 'EUR');
