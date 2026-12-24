import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:expense_core/expense_core.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/features/groups/domain/group.dart';

/// Reads what counts in the balances of the groups, for expense_core to add it up. A balance itself is never
/// saved.
///
/// Only groups that are completely loaded are in the results: the others have no balance yet. Deleted expenses
/// do not count, and neither does what is not in the currency of its group: a change that the server will
/// reject or has rejected (docs/SYNC_CONTRACT.md, "Balance").
extension GroupLedgers on AppDatabase {
  static const _expenseCounts =
      'e.group_id = g.id AND e.currency = g.default_currency '
      'AND NOT e.is_deleted';
  static const _paymentCounts =
      's.group_id = g.id AND s.currency = g.default_currency';

  /// What a total over several groups cannot know: whether a group that the server lists is still loading, and
  /// the ids of those that this app cannot read. Nobody should wait for these.
  Future<({bool isLoading, Set<String> unreadable})> readMissing() async {
    final isSynced = (await select(syncState).getSingle()).epoch != null;
    final rows = await select(missingGroups).get();
    return (
      isLoading: !isSynced || rows.any((row) => !row.isUnreadable),
      unreadable: {
        for (final row in rows)
          if (row.isUnreadable) row.groupId,
      },
    );
  }

  /// The expenses and payments of every complete group by its id, or only of those in [groupIds].
  Future<Map<String, List<LedgerEntry>>> readLedgers({
    Set<String>? groupIds,
  }) async {
    final isWanted = groupIds == null
        ? 'g.is_complete'
        : 'g.is_complete AND g.id IN (SELECT value FROM json_each(?))';
    Future<List<QueryRow>> read(String query) => customSelect(
      query,
      variables: [
        if (groupIds != null) Variable(jsonEncode([...groupIds])),
      ],
    ).get();

    final ledgers = <String, List<LedgerEntry>>{
      for (final row in await read(
        'SELECT g.id FROM "groups" g WHERE $isWanted',
      ))
        row.read('id'): [],
    };
    // One row for each expense. With one for each person in it, a large group takes several times as long.
    for (final row in await read(
      'SELECT e.group_id, e.currency, e.total_minor, '
      '(SELECT json_group_object(member_id, paid_minor) FROM expense_payers '
      'WHERE expense_id = e.id) AS paid, '
      '(SELECT json_group_object(member_id, owed_minor) FROM expense_splits '
      'WHERE expense_id = e.id) AS owed '
      'FROM "groups" g JOIN expenses e ON $_expenseCounts '
      'WHERE $isWanted',
    )) {
      final currency = row.read<String>('currency');
      ledgers[row.read<String>('group_id')]!.add(
        LedgerEntry.expense(
          total: Money(row.read('total_minor'), currency),
          paid: amountsFrom(row.read('paid'), currency),
          owed: amountsFrom(row.read('owed'), currency),
        ),
      );
    }
    for (final row in await read(
      'SELECT s.* FROM "groups" g JOIN settlements s ON $_paymentCounts '
      'WHERE $isWanted',
    )) {
      ledgers[row.read<String>('group_id')]!.add(_paymentFrom(row));
    }
    return ledgers;
  }

  /// The balance of the person [userId] in every complete group, by the id of the group. It reads only what
  /// names this person, so it is fast enough for a list. Null: "Balance not available" ([balancesFrom]).
  Future<Map<String, Money?>> readBalancesOf(String userId) async {
    final members = {
      for (final row in await customSelect(
        'SELECT g.id, g.default_currency, g.simplify_debts, m.id AS member_id '
        'FROM "groups" g JOIN group_members m ON m.group_id = g.id '
        'WHERE g.is_complete AND m.user_id = ?',
        variables: [Variable(userId)],
      ).get())
        row.read<String>('id'): (
          id: row.read<String>('member_id'),
          currency: row.read<String>('default_currency'),
          simplify: row.read<bool>('simplify_debts'),
        ),
    };
    // Only in these can an amount be beyond the limit, also one that does not name this person.
    final largest = {
      for (final row in await customSelect(
        'SELECT g.id FROM "groups" g WHERE g.is_complete AND '
        '(SELECT total(e.total_minor) FROM expenses e WHERE $_expenseCounts) + '
        '(SELECT total(s.amount_minor) FROM settlements s '
        'WHERE $_paymentCounts) > ?',
        variables: [const Variable(Money.maxAmountMinor)],
      ).get())
        row.read<String>('id'),
    };
    final ledgers = {
      for (final id in members.keys) id: <LedgerEntry>[],
      if (largest.isNotEmpty) ...await readLedgers(groupIds: largest),
    };
    Future<List<QueryRow>> read(String columns, String joins, String where) =>
        customSelect(
          'SELECT $columns FROM group_members m '
          'JOIN "groups" g ON g.id = m.group_id AND g.is_complete $joins '
          'WHERE m.user_id = ? AND $where',
          variables: [Variable(userId)],
        ).get();

    for (final row in await read(
      'e.group_id, e.currency, e.total_minor, p.paid_minor, s.owed_minor',
      'JOIN expenses e ON $_expenseCounts '
          'LEFT JOIN expense_payers p '
          'ON p.expense_id = e.id AND p.member_id = m.id '
          'LEFT JOIN expense_splits s '
          'ON s.expense_id = e.id AND s.member_id = m.id',
      '(p.member_id IS NOT NULL OR s.member_id IS NOT NULL)',
    )) {
      final groupId = row.read<String>('group_id');
      if (largest.contains(groupId)) continue;
      Money? money(String column) => switch (row.readNullable<int>(column)) {
        null => null,
        final minor => Money(minor, row.read('currency')),
      };
      ledgers[groupId]!.add(
        LedgerEntry.expenseOfOne(
          members[groupId]!.id,
          total: money('total_minor')!,
          paid: money('paid_minor'),
          owed: money('owed_minor'),
        ),
      );
    }
    for (final row in await read(
      's.*',
      'JOIN settlements s ON $_paymentCounts',
      'm.id IN (s.from_member, s.to_member)',
    )) {
      final groupId = row.read<String>('group_id');
      if (largest.contains(groupId)) continue;
      ledgers[groupId]!.add(_paymentFrom(row));
    }
    Money? balanceIn(String groupId) {
      final (:id, :currency, :simplify) = members[groupId]!;
      final entries = ledgers[groupId]!;
      final nets = largest.contains(groupId)
          ? balancesFrom(entries, currency: currency, simplify: simplify)?.nets
          : netBalances(entries, currency: currency);
      return nets == null ? null : nets[id] ?? Money(0, currency);
    }

    return {for (final groupId in members.keys) groupId: balanceIn(groupId)};
  }

  static LedgerEntry _paymentFrom(QueryRow row) => LedgerEntry.payment(
    fromMember: row.read('from_member'),
    toMember: row.read('to_member'),
    amount: Money(row.read('amount_minor'), row.read('currency')),
  );
}

/// The balances and debts that come from all [entries] of a group. Null: one of the amounts is beyond the
/// limit of [Money], which only invented amounts reach. Every screen says "Balance not available" for this
/// group then.
GroupBalances? balancesFrom(
  List<LedgerEntry> entries, {
  required String currency,
  required bool simplify,
}) {
  try {
    return GroupBalances(
      nets: netBalances(entries, currency: currency),
      debts: groupDebts(entries, currency: currency, simplify: simplify),
    );
  } on RangeError {
    return null;
  }
}

/// Reads amounts by member id, as `json_group_object` writes them.
Map<String, Money> amountsFrom(String json, String currency) => {
  for (final MapEntry(key: memberId, value: minor)
      in (jsonDecode(json) as Map<String, Object?>).entries)
    memberId: Money(minor! as int, currency),
};
