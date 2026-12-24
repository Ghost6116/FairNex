/// Whether somebody uses this device, and who.
sealed class AccountState {
  const AccountState();

  /// The id of the person at the server. It also names their local database. Null when nobody uses the device.
  String? get userId;
}

/// Nobody uses this device, so the app shows the sign-in pages.
final class SignedOut extends AccountState {
  const SignedOut({this.endedByServer = false});

  /// The server ended the session, for example after "Sign out on all devices" elsewhere.
  ///
  /// The local data is still there. It opens again when the same person signs in.
  final bool endedByServer;

  @override
  String? get userId => null;

  @override
  bool operator ==(Object other) =>
      other is SignedOut && other.endedByServer == endedByServer;

  @override
  int get hashCode => endedByServer.hashCode;
}

/// Somebody uses this device, also while it is offline.
final class SignedIn extends AccountState {
  const SignedIn(this.userId, {required this.canSync});

  @override
  final String userId;

  /// False when the saved sign-in is lost: the data stays usable, but nothing is sent or loaded until
  /// the person signs in again.
  final bool canSync;

  @override
  bool operator ==(Object other) =>
      other is SignedIn && other.userId == userId && other.canSync == canSync;

  @override
  int get hashCode => Object.hash(userId, canSync);
}
