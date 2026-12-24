import 'package:drift/drift.dart';
import 'package:expense_core/expense_core.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/db/watching.dart';
import 'package:user_app/core/sync/ids.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/text_line.dart';
import 'package:user_app/features/expenses/domain/day.dart';
import 'package:user_app/features/settle_up/domain/payment.dart';
import 'package:user_app/features/settle_up/domain/payment_method.dart';
import 'package:uuid/uuid.dart';

part 'settlement_repository.g.dart';

/// Reads and adds the payments in one person's groups on this device, also in the hidden ones. It works
/// offline: the sync sends them.
///
/// [record] and [undo] fail with a [PaymentException] when that is not possible any more, and with an
/// [ArgumentError] for what a form has to check first.
class SettlementRepository {
  /// Works for the person with the id [_userId], whose data is in [_database].
  SettlementRepository(this._database, this._userId);

  final AppDatabase _database;
  final String _userId;

  /// The id for a new payment.
  static String newId() => const Uuid().v4();

  /// The payments of a group and the rows that undo one, the newest day first.
  Stream<List<Payment>> watchGroup(String groupId) => _database
      .watchTables({
        _database.groups,
        _database.groupMembers,
        _database.settlements,
        _database.outbox,
      }, () => _read(groupId))
      .distinct(listEquals);

  /// Records that [fromMember] has paid [amount] to [toMember]. Any member can do that, also for two others,
  /// and with any amount.
  ///
  /// The form takes a new [id] when it opens, so that a second tap on "Save" does not make a second payment.
  Future<void> record({
    required String id,
    required String groupId,
    required String fromMember,
    required String toMember,
    required Money amount,
    required PaymentMethod method,
    required Day day,
    String note = '',
  }) async {
    final cleanNote = cleanLine(note);
    if (amount.amountMinor < 1 ||
        amount.amountMinor > maxEntryMinor ||
        fromMember == toMember ||
        cleanNote.runes.length > Payment.maxNoteLength) {
      throw ArgumentError('This payment cannot be recorded');
    }
    await _database.transaction(() async {
      if (await _row(id) != null) return;
      final group = await (_database.select(
        _database.groups,
      )..where((row) => row.id.equals(groupId))).getSingleOrNull();
      if (group == null) throw const PaymentException(PaymentProblem.gone);
      if (amount.currency != group.defaultCurrency) {
        throw const PaymentException(PaymentProblem.anotherCurrency);
      }
      await _add(
        SettlementsCompanion.insert(
          id: id,
          groupId: groupId,
          fromMember: fromMember,
          toMember: toMember,
          amountMinor: amount.amountMinor,
          currency: amount.currency,
          method: method,
          note: Value(cleanNote.isEmpty ? null : cleanNote),
          settledOn: '$day',
          createdBy: _userId,
          createdAt: DateTime.now().toUtc(),
        ),
      );
    });
  }

  /// Undoes the payment [paymentId] with a second row in the other direction. When it is undone already,
  /// nothing happens.
  Future<void> undo(String paymentId) => _database.transaction(() async {
    final payment = await _row(paymentId);
    if (payment == null) throw const PaymentException(PaymentProblem.gone);
    if (payment.reversesId != null) {
      throw ArgumentError('An undo cannot be undone');
    }
    final id = undoIdOf(paymentId);
    if (await _row(id) != null) return;
    final change = await _database.changeOf(OutboxKind.payment, paymentId);
    if (change?.state == OutboxState.rejected) {
      throw const PaymentException(PaymentProblem.notSaved);
    }
    // The same row that the server makes.
    await _add(
      SettlementsCompanion.insert(
        id: id,
        groupId: payment.groupId,
        fromMember: payment.toMember,
        toMember: payment.fromMember,
        amountMinor: payment.amountMinor,
        currency: payment.currency,
        method: payment.method,
        settledOn: payment.settledOn,
        reversesId: Value(paymentId),
        createdBy: _userId,
        createdAt: DateTime.now().toUtc(),
      ),
    );
  });

  Future<void> _add(SettlementsCompanion payment) async {
    final groupId = payment.groupId.value;
    final active = await _activeMembersOf(groupId);
    if (!active.containsAll([
      payment.fromMember.value,
      payment.toMember.value,
    ])) {
      throw const PaymentException(PaymentProblem.memberLeft);
    }
    await _database.into(_database.settlements).insert(payment);
    await _database.noteChange(
      OutboxKind.payment,
      payment.id.value,
      groupId: groupId,
    );
  }

  Future<SettlementRow?> _row(String id) => (_database.select(
    _database.settlements,
  )..where((row) => row.id.equals(id))).getSingleOrNull();

  Future<Set<String>> _activeMembersOf(String groupId) async {
    final members =
        await (_database.select(_database.groupMembers)..where(
              (row) => row.groupId.equals(groupId) & row.hasLeft.equals(false),
            ))
            .get();
    return {for (final member in members) member.id};
  }

  Future<List<Payment>> _read(String groupId) async {
    final group = await (_database.select(
      _database.groups,
    )..where((row) => row.id.equals(groupId))).getSingleOrNull();
    if (group == null) return const [];
    final active = await _activeMembersOf(groupId);
    final changes = {
      for (final change
          in await (_database.select(_database.outbox)..where(
                (row) =>
                    row.kind.equalsValue(OutboxKind.payment) &
                    row.groupId.equals(groupId),
              ))
              .get())
        change.rowId: change,
    };
    final rows =
        await (_database.select(_database.settlements)
              ..where((row) => row.groupId.equals(groupId))
              ..orderBy([
                (row) => OrderingTerm.desc(row.settledOn),
                (row) => OrderingTerm.desc(row.createdAt),
                (row) => OrderingTerm.desc(row.id),
              ]))
            .get();
    final undone = {for (final row in rows) ?row.reversesId};
    return [
      for (final row in rows)
        _paymentFrom(
          row,
          change: changes[row.id],
          isUndone: undone.contains(row.id),
          areBothThere: active.containsAll([row.fromMember, row.toMember]),
          counts: row.currency == group.defaultCurrency,
        ),
    ];
  }

  Payment _paymentFrom(
    SettlementRow row, {
    required OutboxRow? change,
    required bool isUndone,
    required bool areBothThere,
    required bool counts,
  }) {
    final isRejected = change?.state == OutboxState.rejected;
    return Payment(
      id: row.id,
      groupId: row.groupId,
      fromMember: row.fromMember,
      toMember: row.toMember,
      amount: Money(row.amountMinor, row.currency),
      method: row.method,
      note: row.note,
      day: Day.tryParse(row.settledOn)!,
      createdBy: memberIdOf(groupId: row.groupId, userId: row.createdBy),
      createdAt: row.createdAt,
      reversesId: row.reversesId,
      isUndone: isUndone,
      canUndo:
          row.reversesId == null && !isUndone && !isRejected && areBothThere,
      counts: counts,
      isWaiting: change?.state == OutboxState.waiting,
      rejected: isRejected ? change!.asRejected : null,
    );
  }
}

/// The payments of the person who uses this device. Null when nobody does.
@Riverpod(keepAlive: true)
SettlementRepository? settlementRepository(Ref ref) =>
    forCurrentPerson(ref, SettlementRepository.new);
