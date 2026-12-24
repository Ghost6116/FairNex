import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:expense_core/expense_core.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/db/watching.dart';
import 'package:user_app/core/sync/expense_sync.dart';
import 'package:user_app/core/sync/ids.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart' show Json;
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/core/sync/text_line.dart';
import 'package:user_app/features/expenses/domain/day.dart';
import 'package:user_app/features/expenses/domain/expense.dart';
import 'package:user_app/features/groups/data/group_ledgers.dart';
import 'package:uuid/uuid.dart';

part 'expense_repository.g.dart';

/// Reads and saves the expenses of one person's groups on this device, also of the hidden ones. It works
/// offline: the sync sends the changes.
///
/// [save] and [delete] fail with an [ExpenseException] when that is not possible any more, and with an
/// [ArgumentError] for what a form has to check first.
class ExpenseRepository {
  /// Works for the person with the id [_userId], whose data is in [_database].
  ExpenseRepository(this._database, this._userId)
    : _sync = ExpenseSync(_database);

  /// The largest expense that is sent, in bytes of JSON. That always fits into the 64 KB of the server.
  static const _maxBytes = 50000;

  /// What must stay as it is after somebody in the expense has left.
  static const _amountKeys = [
    'total_minor',
    'currency',
    'split_method',
    'payers',
    'splits',
    'items',
  ];

  final AppDatabase _database;
  final String _userId;
  final ExpenseSync _sync;

  /// The id for a new [ExpenseDraft].
  static String newId() => const Uuid().v4();

  /// The expenses of a group, the newest day first. With a [limit], only the first ones: raise it to show more.
  Stream<List<ExpenseEntry>> watchGroup(String groupId, {int? limit}) =>
      _database
          .watchTables(
            _tables,
            () async => [
              for (final row in await _readRows('e.group_id = ?', [
                Variable(groupId),
              ], limit: limit))
                _entryFrom(row),
            ],
          )
          .distinct(listEquals);

  /// The expenses in all groups for which the friend with the user id [friendId] owes the person something, or
  /// the other way round, the newest day first.
  Stream<List<SharedExpense>> watchWith(String friendId) => _database
      .watchTables(_tables, () => _readWith(friendId))
      .distinct(listEquals);

  /// One expense. Null: it is not on this device, or it is deleted.
  Stream<ExpenseDetails?> watch(String expenseId) =>
      _database.watchTables(_tables, () => _read(expenseId)).distinct();

  late final _tables = <TableInfo<Table, Object?>>{
    _database.groups,
    _database.groupMembers,
    // Payers, splits and items only ever change together with their expense.
    _database.expenses,
    _database.outbox,
  };

  /// Saves a new expense, or a new version of one that is there already.
  ///
  /// The form checks it with `computeSplit`, `checkPayers` and `lineProblemOf`. Everybody in it has to be in
  /// the group; those who left can stay in an expense whose amounts do not change.
  Future<void> save(ExpenseDraft draft) async {
    final ExpenseDraft(:id, :groupId, :total, :split) = draft;
    final shares = computeSplit(expenseId: id, total: total, input: split);
    if (shares is! ValidSplit ||
        checkPayers(total: total, paid: draft.paid) != null ||
        !_isLine(draft.description, ExpenseDraft.maxDescriptionLength) ||
        !_itemsOf(split)
            .every((i) => _isLine(i.label, ExpenseDraft.maxLabelLength))) {
      throw ArgumentError('This expense cannot be saved');
    }

    await _database.transaction(() async {
      final group = await (_database.select(
        _database.groups,
      )..where((row) => row.id.equals(groupId))).getSingleOrNull();
      if (group == null) {
        throw const ExpenseException(ExpenseProblem.groupGone);
      }
      final stored = await _row(id);
      if (stored != null && stored.groupId != groupId) {
        throw ArgumentError('An expense stays in its group');
      }
      if (stored != null && stored.isDeleted) {
        throw const ExpenseException(ExpenseProblem.deleted);
      }
      if (total.currency != group.defaultCurrency) {
        throw const ExpenseException(ExpenseProblem.anotherCurrency);
      }

      final before = stored == null ? null : await _sync.contentOf(id);
      await _write(draft, shares.shares, stored);
      final after = await _sync.contentOf(id);
      // From here on, an exception takes everything back.
      if (utf8.encode(jsonEncode(after)).length > _maxBytes) {
        throw const ExpenseException(ExpenseProblem.tooLarge);
      }
      final change = await _database.changeOf(OutboxKind.expense, id);
      final hasSomebodyWhoLeft =
          await _hasSomebodyWhoLeft(after) ||
          _isLockable(stored, change?.state) &&
              await _hasSomebodyWhoLeft(before!);
      if (hasSomebodyWhoLeft &&
          (before == null || !_areSame(before, after, _amountKeys))) {
        throw const ExpenseException(ExpenseProblem.memberLeft);
      }
      // Saving the same again must not undo what somebody else has changed since.
      if (before != null &&
          change == null &&
          _areSame(before, after, after.keys)) {
        return;
      }
      await _noteChange(id, groupId);
    });
  }

  /// Deletes an expense for everybody. When it is deleted already, nothing happens.
  Future<void> delete(String expenseId) => _database.transaction(() async {
    final stored = await _row(expenseId);
    if (stored == null || stored.isDeleted) return;
    final change = await _database.changeOf(OutboxKind.expense, expenseId);
    if (_isLockable(stored, change?.state) &&
        await _hasSomebodyWhoLeft(await _sync.contentOf(expenseId))) {
      throw const ExpenseException(ExpenseProblem.memberLeft);
    }
    // It is also sent when the server does not seem to have the expense: the first request can still be on the
    // way.
    await _sync.markDeleted(expenseId);
    await _noteChange(expenseId, stored.groupId);
  });

  /// Whether the amounts of the [stored] expense stay as they are once somebody in it has left. The server
  /// refuses another version then, also while a new text still waits here.
  ///
  /// Not when the server does not have it yet. And after a rejected change, this device does not know who is in
  /// the version of the server.
  static bool _isLockable(ExpenseRow? stored, OutboxState? change) =>
      stored?.rev != null && change != OutboxState.rejected;

  Future<void> _noteChange(String expenseId, String groupId) async {
    await (_database.update(
      _database.expenses,
    )..where((row) => row.id.equals(expenseId))).write(
      ExpensesCompanion(
        updatedBy: Value(_userId),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    await _database.noteChange(OutboxKind.expense, expenseId, groupId: groupId);
  }

  Future<void> _write(
    ExpenseDraft draft,
    List<SplitShare> shares,
    ExpenseRow? stored,
  ) async {
    final id = draft.id;
    final now = DateTime.now().toUtc();
    await _database
        .into(_database.expenses)
        .insertOnConflictUpdate(
          ExpensesCompanion.insert(
            id: id,
            groupId: draft.groupId,
            description: cleanLine(draft.description),
            totalMinor: draft.total.amountMinor,
            currency: draft.total.currency,
            splitMethod: draft.split.method,
            expenseDate: '${draft.day}',
            createdBy: stored?.createdBy ?? _userId,
            updatedBy: stored?.updatedBy ?? _userId,
            createdAt: stored?.createdAt ?? now,
            updatedAt: stored?.updatedAt ?? now,
          ),
        );
    await _database.batch((batch) {
      batch
        ..deleteWhere(
          _database.expensePayers,
          (row) => row.expenseId.equals(id),
        )
        ..deleteWhere(
          _database.expenseSplits,
          (row) => row.expenseId.equals(id),
        )
        ..deleteWhere(_database.expenseItems, (row) => row.expenseId.equals(id))
        ..deleteWhere(
          _database.expenseItemMembers,
          (row) => row.expenseId.equals(id),
        )
        ..insertAll(_database.expensePayers, [
          for (final MapEntry(key: memberId, value: paid) in draft.paid.entries)
            if (paid.amountMinor > 0)
              ExpensePayersCompanion.insert(
                expenseId: id,
                memberId: memberId,
                paidMinor: paid.amountMinor,
              ),
        ])
        ..insertAll(_database.expenseSplits, [
          for (final share in shares)
            ExpenseSplitsCompanion.insert(
              expenseId: id,
              memberId: share.memberId,
              owedMinor: share.owed.amountMinor,
              weight: Value(share.weight),
            ),
        ]);
      for (final (index, item) in _itemsOf(draft.split).indexed) {
        batch
          ..insert(
            _database.expenseItems,
            ExpenseItemsCompanion.insert(
              expenseId: id,
              position: index + 1,
              label: cleanLine(item.label),
              amountMinor: item.amount.amountMinor,
            ),
          )
          ..insertAll(_database.expenseItemMembers, [
            for (final memberId in item.memberIds)
              ExpenseItemMembersCompanion.insert(
                expenseId: id,
                position: index + 1,
                memberId: memberId,
              ),
          ]);
      }
    });
  }

  Future<ExpenseRow?> _row(String expenseId) => (_database.select(
    _database.expenses,
  )..where((row) => row.id.equals(expenseId))).getSingleOrNull();

  /// Whether a payer or somebody with a share in [content] is not in the group, or not any more.
  Future<bool> _hasSomebodyWhoLeft(Json content) async {
    final people = {
      for (final list in ['payers', 'splits'])
        for (final row in content[list]! as List<Json>)
          row['member_id']! as String,
    };
    final active = await _database.groupMembers
        .count(
          where: (row) =>
              row.id.isIn(people) &
              row.groupId.equals(content['group_id']! as String) &
              row.hasLeft.equals(false),
        )
        .getSingle();
    return active < people.length;
  }

  static bool _areSame(Json one, Json other, Iterable<String> keys) {
    String textOf(Json content) =>
        jsonEncode([for (final key in keys) content[key]]);
    return textOf(one) == textOf(other);
  }

  static List<SplitItem> _itemsOf(SplitInput split) =>
      split is ItemizedSplit ? split.items : const [];

  static bool _isLine(String typed, int maxLength) =>
      lineProblemOf(typed, maxLength: maxLength) == null;

  /// The expenses that a list shows, with what is needed for each one: the newest day first.
  Future<List<QueryRow>> _readRows(
    String where,
    List<Variable<Object>> variables, {
    int? limit,
  }) => _database
      .customSelect(
        'SELECT e.*, g.default_currency, m.id AS my_id, '
        'o.state, o.last_error, '
        '(SELECT json_group_object(member_id, paid_minor) FROM expense_payers '
        'WHERE expense_id = e.id) AS paid, '
        '(SELECT owed_minor FROM expense_splits '
        'WHERE expense_id = e.id AND member_id = m.id) AS my_owed '
        'FROM expenses e JOIN "groups" g ON g.id = e.group_id '
        'JOIN group_members m ON m.group_id = g.id AND m.user_id = ? '
        "LEFT JOIN outbox o ON o.kind = 'expense' AND o.row_id = e.id "
        // The others still see an expense that could not be deleted.
        "WHERE (NOT e.is_deleted OR o.state = 'rejected') AND $where "
        'ORDER BY e.expense_date DESC, e.created_at DESC, e.id DESC LIMIT ?',
        variables: [Variable(_userId), ...variables, Variable(limit ?? -1)],
      )
      .get();

  ExpenseEntry _entryFrom(QueryRow row) {
    final expense = _database.expenses.map(row.data);
    final total = Money(expense.totalMinor, expense.currency);
    final payers = amountsFrom(row.read('paid'), expense.currency);
    final myId = row.read<String>('my_id');
    final myOwed = row.readNullable<int>('my_owed');
    final state = row.readNullable<String>('state');
    final isRejected = state == OutboxState.rejected.name;
    return ExpenseEntry(
      id: expense.id,
      groupId: expense.groupId,
      description: expense.description,
      total: total,
      day: Day.tryParse(expense.expenseDate)!,
      createdAt: expense.createdAt,
      payers: payers,
      myPart: myOwed == null && !payers.containsKey(myId)
          ? null
          : LedgerEntry.expenseOfOne(
              myId,
              total: total,
              paid: payers[myId],
              owed: myOwed == null ? null : Money(myOwed, expense.currency),
            ).nets[myId],
      counts:
          !expense.isDeleted &&
          expense.currency == row.read<String>('default_currency'),
      isDeleted: expense.isDeleted,
      isWaiting: state == OutboxState.waiting.name,
      rejected: isRejected
          ? RejectedChange(
              OutboxKind.expense,
              expense.id,
              row.readNullable('last_error') ?? '',
            )
          : null,
    );
  }

  Future<List<SharedExpense>> _readWith(String friendId) async {
    // Only a payer gets something back, so one of the two has to be one.
    final rows = await _readRows(
      'EXISTS (SELECT 1 FROM group_members f JOIN expense_payers p '
      'ON p.expense_id = e.id AND p.member_id IN (f.id, m.id) '
      'WHERE f.group_id = e.group_id AND f.user_id = ?)',
      [Variable(friendId)],
    );
    final splits = await _splitsOf([
      for (final row in rows) row.read<String>('id'),
    ]);
    return [
      for (final row in rows)
        ?_sharedFrom(
          _entryFrom(row),
          splits[row.read<String>('id')]!,
          friendId,
        ),
    ];
  }

  /// What everybody owes in the expenses [ids], by the id of the expense.
  Future<Map<String, String>> _splitsOf(List<String> ids) async => {
    for (final row
        in await _database
            .customSelect(
              'SELECT expense_id, json_group_object(member_id, owed_minor) AS owed '
              'FROM expense_splits '
              'WHERE expense_id IN (SELECT value FROM json_each(?)) '
              'GROUP BY expense_id',
              variables: [Variable(jsonEncode(ids))],
            )
            .get())
      row.read('expense_id'): row.read('owed'),
  };

  SharedExpense? _sharedFrom(
    ExpenseEntry expense,
    String owed,
    String friendId,
  ) {
    final currency = expense.total.currency;
    final entry = LedgerEntry.expense(
      total: expense.total,
      paid: expense.payers,
      owed: amountsFrom(owed, currency),
    );
    final between = friendBalance([
      (
        debts: pairwiseDebts([entry], currency: currency),
        me: memberIdOf(groupId: expense.groupId, userId: _userId),
        friend: memberIdOf(groupId: expense.groupId, userId: friendId),
      ),
    ]);
    return between.isEmpty
        ? null
        : SharedExpense(expense: expense, between: between.single);
  }

  Future<ExpenseDetails?> _read(String expenseId) async {
    final rows = await _readRows('e.id = ?', [Variable(expenseId)]);
    if (rows.isEmpty) return null;
    final entry = _entryFrom(rows.single);
    final expense = _database.expenses.map(rows.single.data);
    final content = await _sync.contentOf(expenseId);
    Money money(Object? minor) => Money(minor! as int, expense.currency);
    final shares = [
      for (final split in content['splits']! as List<Json>)
        SplitShare(
          memberId: split['member_id']! as String,
          owed: money(split['owed_minor']),
          weight: split['weight'] as int?,
        ),
    ];
    String memberOf(String userId) =>
        memberIdOf(groupId: expense.groupId, userId: userId);
    return ExpenseDetails(
      entry: entry,
      shares: shares,
      split: SplitInput.fromStored(
        method: expense.splitMethod,
        shares: shares,
        items: [
          for (final item in content['items']! as List<Json>)
            SplitItem(
              label: item['label']! as String,
              amount: money(item['amount_minor']),
              memberIds: {...item['member_ids']! as List<String>},
            ),
        ],
      ),
      createdBy: memberOf(expense.createdBy),
      updatedBy: memberOf(expense.updatedBy),
      updatedAt: expense.updatedAt,
      areAmountsLocked:
          _isLockable(
            expense,
            entry.rejected == null ? null : OutboxState.rejected,
          ) &&
          await _hasSomebodyWhoLeft(content),
    );
  }
}

/// The expenses of the person who uses this device. Null when nobody does.
@Riverpod(keepAlive: true)
ExpenseRepository? expenseRepository(Ref ref) =>
    forCurrentPerson(ref, ExpenseRepository.new);
