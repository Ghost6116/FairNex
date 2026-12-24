import 'package:drift/drift.dart';
import 'package:expense_core/expense_core.dart' show SplitMethod;
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/grouped_sync.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_kind.dart';

/// The expenses with their payers, splits and items. One always goes and comes as a whole.
class ExpenseSync extends GroupedSync<$ExpensesTable, ExpenseRow> {
  const ExpenseSync(super.database);

  @override
  OutboxKind get kind => OutboxKind.expense;

  @override
  String get function => 'save_expense';

  @override
  $ExpensesTable get table => database.expenses;

  @override
  Future<Set<RowRef>> needsOf(String rowId) async {
    final expense = await _expense(rowId).getSingleOrNull();
    if (expense == null) return const {};
    // Whoever shares an item has a split too.
    return {
      (kind: OutboxKind.group, id: expense.groupId),
      for (final payer in await _payersOf(rowId))
        (kind: OutboxKind.member, id: payer.memberId),
      for (final split in await _splitsOf(rowId))
        (kind: OutboxKind.member, id: split.memberId),
    };
  }

  @override
  Future<Json?> payloadOf(OutboxRow change) => contentOf(change.rowId);

  /// The expense [expenseId] in the form in which it is sent. Its lists have a fixed order, so two of them can
  /// be compared.
  Future<Json> contentOf(String expenseId) async {
    final expense = await _expense(expenseId).getSingle();
    final items =
        await (database.select(database.expenseItems)
              ..where((row) => row.expenseId.equals(expenseId))
              ..orderBy([(row) => OrderingTerm.asc(row.position)]))
            .get();
    final sharing = <int, List<String>>{};
    for (final row
        in await (database.select(database.expenseItemMembers)
              ..where((row) => row.expenseId.equals(expenseId))
              ..orderBy([(row) => OrderingTerm.asc(row.memberId)]))
            .get()) {
      (sharing[row.position] ??= []).add(row.memberId);
    }
    return {
      'id': expense.id,
      'group_id': expense.groupId,
      'description': expense.description,
      'total_minor': expense.totalMinor,
      'currency': expense.currency,
      'split_method': expense.splitMethod.name,
      'expense_date': expense.expenseDate,
      'payers': [
        for (final payer in await _payersOf(expenseId))
          {'member_id': payer.memberId, 'paid_minor': payer.paidMinor},
      ],
      'splits': [
        for (final split in await _splitsOf(expenseId))
          {
            'member_id': split.memberId,
            'owed_minor': split.owedMinor,
            'weight': split.weight,
          },
      ],
      'items': [
        for (final item in items)
          {
            'label': item.label,
            'amount_minor': item.amountMinor,
            'member_ids': sharing[item.position] ?? const <String>[],
          },
      ],
      if (expense.isDeleted) 'deleted': true,
    };
  }

  @override
  Future<void> markDeleted(String rowId) =>
      (database.update(table)..where((row) => row.id.equals(rowId))).write(
        const ExpensesCompanion(isDeleted: Value(true)),
      );

  @override
  List<Json> rowsIn(SyncPage page) => page.expenses;

  @override
  Future<void> save(String groupId, List<Json> rows) async {
    if (rows.isEmpty) return;
    final ids = [for (final row in rows) row.id];
    await database.batch((batch) {
      batch
        ..insertAllOnConflictUpdate(table, [
          for (final row in rows) _rowFrom(groupId, row),
        ])
        ..deleteWhere(database.expensePayers, (row) => row.expenseId.isIn(ids))
        ..deleteWhere(database.expenseSplits, (row) => row.expenseId.isIn(ids))
        ..deleteWhere(database.expenseItems, (row) => row.expenseId.isIn(ids))
        ..deleteWhere(
          database.expenseItemMembers,
          (row) => row.expenseId.isIn(ids),
        )
        ..insertAll(database.expensePayers, [
          for (final row in rows)
            for (final payer in row.readRows('payers'))
              ExpensePayersCompanion.insert(
                expenseId: row.id,
                memberId: payer.read('member_id'),
                paidMinor: payer.read('paid_minor'),
              ),
        ])
        ..insertAll(database.expenseSplits, [
          for (final row in rows)
            for (final split in row.readRows('splits'))
              ExpenseSplitsCompanion.insert(
                expenseId: row.id,
                memberId: split.read('member_id'),
                owedMinor: split.read('owed_minor'),
                weight: Value(split.read('weight')),
              ),
        ]);
      for (final row in rows) {
        for (final item in row.readRows('items')) {
          final position = item.read<int>('position');
          batch
            ..insert(
              database.expenseItems,
              ExpenseItemsCompanion.insert(
                expenseId: row.id,
                position: position,
                label: item.read('label'),
                amountMinor: item.read('amount_minor'),
              ),
            )
            ..insertAll(database.expenseItemMembers, [
              for (final memberId in item.readTexts('member_ids'))
                ExpenseItemMembersCompanion.insert(
                  expenseId: row.id,
                  position: position,
                  memberId: memberId,
                ),
            ]);
        }
      }
    });
  }

  static ExpensesCompanion _rowFrom(String groupId, Json row) =>
      ExpensesCompanion.insert(
        id: row.id,
        rev: Value(row.rev),
        groupId: groupId,
        description: row.read('description'),
        totalMinor: row.read('total_minor'),
        currency: row.read('currency'),
        splitMethod: row.readName('split_method', SplitMethod.values),
        expenseDate: row.readDay('expense_date'),
        createdBy: row.read('created_by'),
        updatedBy: row.read('updated_by'),
        createdAt: row.readTime('created_at'),
        updatedAt: row.readTime('updated_at'),
        isDeleted: Value(row['deleted_at'] != null),
      );

  SimpleSelectStatement<$ExpensesTable, ExpenseRow> _expense(String id) =>
      database.select(table)..where((row) => row.id.equals(id));

  Future<List<ExpensePayerRow>> _payersOf(String expenseId) =>
      (database.select(database.expensePayers)
            ..where((row) => row.expenseId.equals(expenseId))
            ..orderBy([(row) => OrderingTerm.asc(row.memberId)]))
          .get();

  Future<List<ExpenseSplitRow>> _splitsOf(String expenseId) =>
      (database.select(database.expenseSplits)
            ..where((row) => row.expenseId.equals(expenseId))
            ..orderBy([(row) => OrderingTerm.asc(row.memberId)]))
          .get();
}
