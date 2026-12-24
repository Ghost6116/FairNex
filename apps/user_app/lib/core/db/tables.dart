import 'package:drift/drift.dart';
import 'package:expense_core/expense_core.dart' show SplitMethod;
import 'package:user_app/features/groups/domain/group_type.dart';
import 'package:user_app/features/settle_up/domain/payment_method.dart';

/// What this copy of the data needs to know for the sync. It has one row, which is made and deleted
/// together with the database (docs/decisions/0004-sync-and-write-path.md).
@DataClassName('SyncStateRow')
class SyncState extends Table {
  @override
  String get tableName => 'sync_state';

  /// Always 1, so there is never a second row.
  late final IntColumn onlyRow = integer()
      .withDefault(const Constant(1))
      .check(onlyRow.equals(1))();

  /// The random id under which the server knows this copy.
  TextColumn get deviceId => text()();

  /// The number of the last change that was made here. It only ever rises.
  IntColumn get lastSeq => integer().withDefault(const Constant(0))();

  /// The epoch of the server at the last sync. Null: never synced.
  IntColumn get epoch => integer().nullable()();

  @override
  Set<Column> get primaryKey => {onlyRow};
}

/// The things that can wait to be sent, in the order in which they are sent.
enum OutboxKind { profile, group, member, expense, payment }

/// Whether a change is still on its way.
enum OutboxState {
  /// Sent as soon as there is a connection.
  waiting,

  /// The server does not accept it. The person decides what happens with it.
  rejected,
}

/// The changes that the server does not have yet: one row for each changed thing, however often it was
/// changed.
@DataClassName('OutboxRow')
class Outbox extends Table {
  @override
  String get tableName => 'outbox';

  TextColumn get kind => textEnum<OutboxKind>()();

  /// The id of the changed row.
  TextColumn get rowId => text()();

  /// The group that the changed row belongs to. Null for the profile.
  TextColumn get groupId => text().nullable()();

  /// Names this change at the server. Every new change of the same thing gets a new one, and a repeated
  /// request keeps it.
  TextColumn get opId => text()();

  /// The number of this change, from [SyncState.lastSeq].
  IntColumn get seq => integer()();

  /// The changed fields with their new values, as JSON. Empty for a thing that is always sent as a whole. When
  /// [opId] is not [sentOpId], they were changed after that request.
  TextColumn get payload => text()();

  /// How often in a row the server gave an error that the app does not know.
  IntColumn get tries => integer().withDefault(const Constant(0))();

  /// Why the server did not save it the last time: a key such as `invalid_payload` or `stale`, or a code.
  /// Never the text of an error. Null: it has not answered since a person made the change.
  TextColumn get lastError => text().nullable()();

  TextColumn get state => textEnum<OutboxState>()();

  /// The request that went out with changed fields and has no certain answer yet: its operation id, its number
  /// and everything in it. It is repeated as it was, whatever the person changes after it. Null: there is none,
  /// or the thing is always sent as a whole.
  TextColumn get sentOpId => text().nullable()();
  IntColumn get sentSeq => integer().nullable()();
  TextColumn get sentPayload => text().nullable()();

  @override
  Set<Column> get primaryKey => {kind, rowId};
}

/// The profile of the person whose database this is.
@DataClassName('ProfileRow')
class Profiles extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text().nullable()();
  TextColumn get avatarPath => text().nullable()();
  TextColumn get defaultCurrency => text().nullable()();

  /// Null: the language of the device.
  TextColumn get locale => text().nullable()();

  /// True after "Discard", and when only a language was chosen before the first sync: until the next sync, the
  /// server has something else than this row, or may have.
  BoolColumn get isOutdated => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Rows that the server numbers. Every change of one takes the next number of its group.
mixin NumberedRows on Table {
  TextColumn get id => text()();

  /// The number of the last change. Null: the server does not have the row, as far as this device knows.
  IntColumn get rev => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// The groups of the person, with the hidden ones.
@DataClassName('GroupRow')
class Groups extends Table with NumberedRows {
  /// Null exactly for a hidden group.
  TextColumn get name => text().nullable()();
  TextColumn get type => textEnum<GroupType>()();
  TextColumn get defaultCurrency => text()();
  BoolColumn get simplifyDebts =>
      boolean().withDefault(const Constant(false))();
  TextColumn get createdBy => text()();

  /// The time of the server. Until that is loaded, the one of this device. The same in the other tables.
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  /// Every change up to this number is loaded.
  IntColumn get cursor => integer().withDefault(const Constant(0))();

  /// False while pages are missing. The amounts of the group mean nothing then.
  BoolColumn get isComplete => boolean().withDefault(const Constant(false))();
}

/// Groups that the server lists for the person and whose balance this device does not have. A total over
/// several groups needs to know about them.
@DataClassName('MissingGroupRow')
class MissingGroups extends Table {
  TextColumn get groupId => text()();

  /// False: nothing of the group is loaded yet. True: this app cannot read it, for example because it comes
  /// from a later version. Nobody should wait for it then.
  BoolColumn get isUnreadable => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {groupId};
}

/// The people in the groups, also those who left.
@DataClassName('GroupMemberRow')
@TableIndex.sql(
  // "If not exists" in every index: a start that was stopped halfway creates everything again.
  'CREATE INDEX IF NOT EXISTS group_members_by_group ON group_members (group_id)',
)
class GroupMembers extends Table with NumberedRows {
  TextColumn get groupId =>
      text().references(Groups, #id, onDelete: KeyAction.cascade)();

  /// Null: somebody without an account.
  TextColumn get userId => text().nullable()();

  /// Null: the account is deleted.
  TextColumn get name => text().nullable()();
  TextColumn get avatarPath => text().nullable()();
  BoolColumn get isOwner => boolean().withDefault(const Constant(false))();
  BoolColumn get hasLeft => boolean().withDefault(const Constant(false))();
}

/// The expenses of the groups, also deleted ones.
@DataClassName('ExpenseRow')
@TableIndex.sql(
  'CREATE INDEX IF NOT EXISTS expenses_by_day ON expenses '
  '(group_id, expense_date, created_at, id)',
)
class Expenses extends Table with NumberedRows {
  TextColumn get groupId =>
      text().references(Groups, #id, onDelete: KeyAction.cascade)();
  TextColumn get description => text()();
  IntColumn get totalMinor => integer()();
  TextColumn get currency => text()();
  TextColumn get splitMethod => textEnum<SplitMethod>()();

  /// The day that the person chose, as `2026-12-23`. It has no time zone.
  TextColumn get expenseDate => text()();
  TextColumn get createdBy => text()();
  TextColumn get updatedBy => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
}

/// Who paid how much for an expense.
@DataClassName('ExpensePayerRow')
class ExpensePayers extends Table {
  TextColumn get expenseId =>
      text().references(Expenses, #id, onDelete: KeyAction.cascade)();
  TextColumn get memberId => text()();
  IntColumn get paidMinor => integer()();

  @override
  Set<Column> get primaryKey => {expenseId, memberId};

  @override
  bool get withoutRowId => true;
}

/// Who owes how much for an expense.
@DataClassName('ExpenseSplitRow')
class ExpenseSplits extends Table {
  TextColumn get expenseId =>
      text().references(Expenses, #id, onDelete: KeyAction.cascade)();
  TextColumn get memberId => text()();
  IntColumn get owedMinor => integer()();

  /// What the person typed, for some of the split methods (docs/SYNC_CONTRACT.md, "Weights and items").
  IntColumn get weight => integer().nullable()();

  @override
  Set<Column> get primaryKey => {expenseId, memberId};

  @override
  bool get withoutRowId => true;
}

/// The items of a receipt. Their positions are 1, 2, 3 and so on.
@DataClassName('ExpenseItemRow')
class ExpenseItems extends Table {
  TextColumn get expenseId =>
      text().references(Expenses, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get label => text()();
  IntColumn get amountMinor => integer()();

  @override
  Set<Column> get primaryKey => {expenseId, position};

  @override
  bool get withoutRowId => true;
}

/// Who shares an item.
@DataClassName('ExpenseItemMemberRow')
class ExpenseItemMembers extends Table {
  TextColumn get expenseId =>
      text().references(Expenses, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get memberId => text()();

  @override
  Set<Column> get primaryKey => {expenseId, position, memberId};

  @override
  bool get withoutRowId => true;
}

/// The payments between members. They are only ever added.
@DataClassName('SettlementRow')
@TableIndex.sql(
  'CREATE INDEX IF NOT EXISTS settlements_by_day ON settlements '
  '(group_id, settled_on, created_at, id)',
)
class Settlements extends Table with NumberedRows {
  TextColumn get groupId =>
      text().references(Groups, #id, onDelete: KeyAction.cascade)();
  TextColumn get fromMember => text()();
  TextColumn get toMember => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text()();
  TextColumn get method => textEnum<PaymentMethod>()();
  TextColumn get note => text().nullable()();

  /// A day like [Expenses.expenseDate].
  TextColumn get settledOn => text()();

  /// The payment that this one undoes.
  TextColumn get reversesId => text().nullable()();
  TextColumn get createdBy => text()();
  DateTimeColumn get createdAt => dateTime()();
}

/// The accepted friends. Every sync brings the whole list.
@DataClassName('FriendRow')
class Friends extends Table {
  /// Names the friendship, not the person.
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text().nullable()();
  TextColumn get avatarPath => text().nullable()();

  /// The hidden group of the two.
  TextColumn get directGroupId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// The open friend requests in both directions. Every sync brings the whole list.
@DataClassName('FriendRequestRow')
class FriendRequests extends Table {
  /// Names the friendship that it can become.
  TextColumn get id => text()();
  BoolColumn get isIncoming => boolean()();

  /// The address that the person has asked. Null for an incoming one.
  TextColumn get email => text().nullable()();

  /// Who asks, with name and picture. Null for an outgoing one.
  TextColumn get userId => text().nullable()();
  TextColumn get name => text().nullable()();
  TextColumn get avatarPath => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Groups that are gone while changes still waited in them. It stays until the person has seen it.
@DataClassName('LostChangesRow')
class LostChanges extends Table {
  TextColumn get groupId => text()();

  /// The name of the group, or of the friend for a hidden one.
  TextColumn get name => text().nullable()();

  /// How many changes were never saved for the others.
  IntColumn get changes => integer()();

  @override
  Set<Column> get primaryKey => {groupId};
}
