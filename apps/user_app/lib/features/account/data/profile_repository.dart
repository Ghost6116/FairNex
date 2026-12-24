import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/db/app_database.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/db/tables.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_api.dart' show Json;
import 'package:user_app/core/sync/text_line.dart';
import 'package:user_app/features/account/domain/profile.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

part 'profile_repository.g.dart';

/// Reads and saves the profile of one person on this device. It works offline: the sync sends the changes.
class ProfileRepository {
  /// Works for the person with the id [_userId], whose data is in [_database].
  ProfileRepository(this._database, this._userId);

  static final _currency = RegExp(r'^[A-Z]{3}$');
  static final _locale = RegExp(r'^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$');

  final AppDatabase _database;
  final String _userId;

  /// The profile and every later change of it. Null: this device does not know it yet, or does not know
  /// whether the server has the name and the currency that are missing here.
  Stream<Profile?> watch() => _row.watchSingleOrNull().map((row) {
    if (row == null) return null;
    final profile = Profile(
      id: row.id,
      displayName: row.displayName,
      defaultCurrency: row.defaultCurrency,
      locale: row.locale,
    );
    return row.isOutdated && !profile.isSetUp ? null : profile;
  });

  /// Saves a new name, currency or language. What is null stays as it is.
  ///
  /// The form checks the name with [nameProblemOf] first and offers only real currencies.
  Future<void> save({
    String? displayName,
    String? defaultCurrency,
    String? locale,
  }) async {
    if (displayName != null && nameProblemOf(displayName) != null) {
      throw ArgumentError('This name cannot be saved');
    }
    if (defaultCurrency != null && !_currency.hasMatch(defaultCurrency)) {
      throw ArgumentError('This is no currency code');
    }
    _checkLocale(locale);
    await _save({
      if (displayName != null) 'display_name': cleanLine(displayName),
      'default_currency': ?defaultCurrency,
      'locale': ?locale,
    });
  }

  /// Saves the language, for example `de`. Null means: the one of the device. It can come before the first
  /// sync.
  Future<void> saveLocale(String? locale) async {
    _checkLocale(locale);
    await _save({'locale': locale});
  }

  static void _checkLocale(String? locale) {
    if (locale != null && (locale.length > 35 || !_locale.hasMatch(locale))) {
      throw ArgumentError('This is no language code');
    }
  }

  Future<void> _save(Json typed) => _database.transaction(() async {
    final row = await _row.getSingleOrNull();
    final saved = {
      'display_name': row?.displayName,
      'default_currency': row?.defaultCurrency,
      'locale': row?.locale,
    };
    // Saving the same again must not undo what another device has changed since. It only counts where the
    // server does not have what is shown here.
    final isSynced = row != null && !row.isOutdated;
    final waiting = await _database.changeOf(OutboxKind.profile, _userId);
    final unsaved = waiting?.fields ?? const {};
    final changes = {
      for (final MapEntry(:key, :value) in typed.entries)
        if (!isSynced || value != saved[key] || unsaved.containsKey(key))
          key: value,
    };
    if (changes.isEmpty) return;

    final after = {...saved, ...changes};
    await _database
        .into(_database.profiles)
        .insertOnConflictUpdate(
          ProfilesCompanion.insert(
            id: _userId,
            displayName: Value(after['display_name'] as String?),
            defaultCurrency: Value(after['default_currency'] as String?),
            locale: Value(after['locale'] as String?),
            // A language alone says nothing about the name: the server may have one.
            isOutdated: Value(row?.isOutdated ?? typed.keys.every(_isLocale)),
          ),
        );
    await _database.noteChange(OutboxKind.profile, _userId, changes: changes);
  });

  static bool _isLocale(String field) => field == 'locale';

  SimpleSelectStatement<$ProfilesTable, ProfileRow> get _row =>
      _database.select(_database.profiles)
        ..where((row) => row.id.equals(_userId));
}

/// Saves the profile of the person who uses this device. Null when nobody does.
@Riverpod(keepAlive: true)
ProfileRepository? profileRepository(Ref ref) {
  final database = ref.watch(currentDatabaseProvider);
  final userId = ref.watch(
    currentAccountProvider.select(
      (account) => account is SignedIn ? account.userId : null,
    ),
  );
  if (database == null || userId == null) return null;
  return ProfileRepository(database, userId);
}

/// The profile of the person who uses this device. Null when nobody does, while it is read, or when this
/// device has never got it from the server.
@Riverpod(keepAlive: true)
class CurrentProfile extends _$CurrentProfile {
  // Not an AsyncValue: that one would show the profile of the last person until the new one is read.
  @override
  Profile? build() {
    final database = ref.watch(currentDatabaseProvider);
    final ready = ref.watch(currentDatabaseReadyProvider.notifier);
    final profiles = ref
        .watch(profileRepositoryProvider)
        ?.watch()
        .listen(
          (profile) => state = profile,
          onError: (Object error, StackTrace stackTrace) =>
              ready.fail(database, error, stackTrace),
        );
    ref.onDispose(() => profiles?.cancel());
    return null;
  }
}

/// Whether the person still has to fill in the profile.
@Riverpod(keepAlive: true)
ProfileSetup profileSetup(Ref ref) =>
    switch (ref.watch(currentProfileProvider)) {
      null => ProfileSetup.unknown,
      Profile(isSetUp: true) => ProfileSetup.done,
      _ => ProfileSetup.missing,
    };
