import 'package:drift/drift.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_kind.dart';

/// The profile of the person. Its row in the outbox holds only what they changed, so a new name on one
/// device and a new currency on another one do not undo each other.
class ProfileSync implements SyncKind {
  const ProfileSync(this._database);

  final AppDatabase _database;

  @override
  OutboxKind get kind => OutboxKind.profile;

  @override
  String get function => 'save_profile';

  @override
  Future<Set<RowRef>> needsOf(String rowId) async => const {};

  @override
  Future<Json?> payloadOf(OutboxRow change) async => change.fields;

  /// Takes over the profile from the server.
  Future<void> applyPulled(Json row) async {
    final id = row['id']! as String;
    // A rejected change stays visible until the person decides about it.
    final change = await _database.changeOf(kind, id);
    final shown = {...row, ...?change?.fields};
    await _database
        .into(_database.profiles)
        .insertOnConflictUpdate(
          ProfilesCompanion.insert(
            id: id,
            displayName: Value(shown['display_name'] as String?),
            avatarPath: Value(shown['avatar_path'] as String?),
            defaultCurrency: Value(shown['default_currency'] as String?),
            locale: Value(shown['locale'] as String?),
            isOutdated: const Value(false),
          ),
        );
  }

  /// A profile has no number, and nobody else can delete it.
  @override
  Future<void> applyAnswer(OutboxRow change, SyncAnswer answer) async {}

  /// The row stays until the next sync replaces it. Without one, the app would ask for a name and a currency
  /// that the server has.
  @override
  Future<void> discard(OutboxRow change) =>
      (_database.update(_database.profiles)
            ..where((row) => row.id.equals(change.rowId)))
          .write(const ProfilesCompanion(isOutdated: Value(true)));

  @override
  Future<void> forget({required Set<String> except}) => (_database.delete(
    _database.profiles,
  )..where((row) => row.id.isNotIn(except))).go();
}
