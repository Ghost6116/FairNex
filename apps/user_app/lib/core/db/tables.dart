import 'package:drift/drift.dart';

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
enum OutboxKind { profile }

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

  /// Names this change at the server. Every new change of the same thing gets a new one, and a repeated
  /// request keeps it.
  TextColumn get opId => text()();

  /// The number of this change, from [SyncState.lastSeq].
  IntColumn get seq => integer()();

  /// The changed fields with their new values, as JSON.
  TextColumn get payload => text()();

  /// How often in a row the server gave an error that the app does not know.
  IntColumn get tries => integer().withDefault(const Constant(0))();

  /// Why the server did not save it the last time: a key such as `invalid_payload` or `stale`, or a code.
  /// Never the text of an error. Null: it has not answered since a person made the change.
  TextColumn get lastError => text().nullable()();

  TextColumn get state => textEnum<OutboxState>()();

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
