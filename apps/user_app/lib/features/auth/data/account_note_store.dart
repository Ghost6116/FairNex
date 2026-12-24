import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:user_app/core/log/app_log.dart';

/// Who uses this device, and whose local data a sign-out has still to empty.
///
/// The session cannot tell that: it can be lost, or belong to somebody who signed in in another tab.
class AccountNote {
  /// Creates a note. Without arguments: nobody uses the device.
  const AccountNote({
    this.userId,
    this.toEmpty = const {},
    this.isEndedByServer = false,
  });

  factory AccountNote._fromJson(String json) => switch (jsonDecode(json)) {
    {'user': final String? userId, 'to_empty': final List<Object?> ids} &&
        final Map<String, Object?> note =>
      AccountNote(
        userId: userId,
        toEmpty: ids.whereType<String>().toSet(),
        isEndedByServer: note['ended'] == true,
      ),
    _ => throw const FormatException(),
  };

  /// The id of the person who uses this device.
  final String? userId;

  /// The ids of the people whose local data is still to be emptied.
  final Set<String> toEmpty;

  /// Nobody uses the device because the server has ended the session. All tabs of a browser and every later
  /// start say so, until the next sign-in.
  final bool isEndedByServer;

  /// [userId] signs in. The device keeps their new data, so an old mark must not empty it.
  AccountNote signedIn(String userId) =>
      AccountNote(userId: userId, toEmpty: {...toEmpty}..remove(userId));

  /// [userId] signs out, and their data is to be emptied.
  AccountNote signedOut(String userId) => AccountNote(
    userId: this.userId == userId ? null : this.userId,
    toEmpty: {...toEmpty, userId},
  );

  /// Nobody uses the device any more, but the data stays for the next sign-in of the same person.
  AccountNote locked({required bool isEndedByServer}) =>
      AccountNote(toEmpty: toEmpty, isEndedByServer: isEndedByServer);

  /// The data of [userId] is empty.
  AccountNote emptied(String userId) => AccountNote(
    userId: this.userId,
    toEmpty: {...toEmpty}..remove(userId),
    isEndedByServer: isEndedByServer,
  );

  String _toJson() => jsonEncode({
    'user': userId,
    'to_empty': toEmpty.toList(),
    if (isEndedByServer) 'ended': true,
  });
}

/// Keeps the [AccountNote] on the device. All tabs of a browser share it.
class AccountNoteStore {
  /// Saves the note in [_preferences], which has no cache and so sees the changes of other tabs.
  AccountNoteStore(this._preferences);

  static const _key = 'account_note';

  final SharedPreferencesAsync _preferences;
  Future<void> _lastUpdate = Future.value();

  /// The note as it is right now. Fails when the device cannot read it.
  Future<AccountNote> read() => update((note) => note);

  /// Changes the note in one write and returns the new one.
  ///
  /// One update waits for the other, so that none is lost.
  Future<AccountNote> update(AccountNote Function(AccountNote note) change) {
    final update = _lastUpdate.then((_) async {
      final before = await _load();
      final after = change(before);
      if (!identical(after, before)) {
        await _preferences.setString(_key, after._toJson());
      }
      return after;
    });
    _lastUpdate = update.then((_) {}, onError: (Object _) {});
    return update;
  }

  Future<AccountNote> _load() async {
    // An error here is not caught: a note that is only out of reach must not be overwritten.
    final json = await _preferences.getString(_key);
    if (json == null) return const AccountNote();
    try {
      return AccountNote._fromJson(json);
    } on FormatException {
      logProblem('The note who uses this device is unreadable');
      return const AccountNote();
    }
  }
}
