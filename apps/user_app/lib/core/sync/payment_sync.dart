import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/grouped_sync.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_kind.dart';
import 'package:user_app/features/settle_up/domain/payment_method.dart';

/// The payments between members, and the rows that undo one. They are only ever added.
class PaymentSync extends GroupedSync<$SettlementsTable, SettlementRow> {
  const PaymentSync(super.database);

  @override
  OutboxKind get kind => OutboxKind.payment;

  @override
  String get function => 'add_settlement';

  @override
  $SettlementsTable get table => database.settlements;

  @override
  Future<Set<RowRef>> needsOf(String rowId) async {
    final payment = await _payment(rowId).getSingleOrNull();
    if (payment == null) return const {};
    return {
      (kind: OutboxKind.group, id: payment.groupId),
      (kind: OutboxKind.member, id: payment.fromMember),
      (kind: OutboxKind.member, id: payment.toMember),
      if (payment.reversesId case final id?) (kind: OutboxKind.payment, id: id),
    };
  }

  @override
  Future<Json?> payloadOf(OutboxRow change) async {
    final payment = await _payment(change.rowId).getSingle();
    return {
      'id': payment.id,
      'group_id': payment.groupId,
      // The server copies the rest of an undo from the payment.
      if (payment.reversesId case final id?)
        'reverses_id': id
      else ...{
        'from_member': payment.fromMember,
        'to_member': payment.toMember,
        'amount_minor': payment.amountMinor,
        'currency': payment.currency,
        'method': payment.method.name,
        'note': payment.note,
        'settled_on': payment.settledOn,
      },
    };
  }

  /// Never the answer to a payment: nobody can delete one.
  @override
  Future<void> markDeleted(String rowId) async {}

  @override
  List<Json> rowsIn(SyncPage page) => page.settlements;

  @override
  Future<void> save(String groupId, List<Json> rows) => database.batch(
    (batch) => batch.insertAllOnConflictUpdate(table, [
      for (final row in rows)
        SettlementsCompanion.insert(
          id: row.id,
          rev: Value(row.rev),
          groupId: groupId,
          fromMember: row.read('from_member'),
          toMember: row.read('to_member'),
          amountMinor: row.read('amount_minor'),
          currency: row.read('currency'),
          method: row.readName('method', PaymentMethod.values),
          note: Value(row.read('note')),
          settledOn: row.readDay('settled_on'),
          reversesId: Value(row.read('reverses_id')),
          createdBy: row.read('created_by'),
          createdAt: row.readTime('created_at'),
        ),
    ]),
  );

  /// After a restored backup, a payment that stayed for its undo can be missing on the server. It is sent like
  /// a new one, and the undo after it. An undo alone would change the balance.
  @override
  Future<void> afterLoad(String groupId) async {
    final missing =
        await (database.select(table)..where(
              (payment) =>
                  payment.groupId.equals(groupId) & payment.rev.isNull(),
            ))
            .get();
    for (final payment in missing) {
      if (await database.changeOf(kind, payment.id) == null) {
        await database.noteChange(kind, payment.id, groupId: groupId);
      }
    }
  }

  SimpleSelectStatement<$SettlementsTable, SettlementRow> _payment(String id) =>
      database.select(table)..where((payment) => payment.id.equals(id));
}
