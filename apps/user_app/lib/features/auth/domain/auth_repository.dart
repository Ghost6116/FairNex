import 'package:user_app/features/auth/domain/account_state.dart';

/// Signs people in and out. Every method that fails throws a `SignInFailure`.
abstract interface class AuthRepository {
  /// Who uses this device right now.
  AccountState get current;

  /// Every later change of [current].
  Stream<AccountState> watch();

  /// The email address of the person who is signed in, or null when it is not known.
  String? get email;

  /// Sends a mail with a code to [email]. It creates the account if there is none.
  Future<void> requestCode(String email);

  /// Signs in with the [code] from the mail that went to [email].
  Future<void> confirmCode({required String email, required String code});

  /// Signs this device out, also offline, and empties its local data. When that is impossible right now, for
  /// example because another tab holds the database, every next start tries again.
  ///
  /// With [everywhere] all other devices are signed out too. If the server did not confirm that, this
  /// device is signed out all the same, and then a `SignInFailure` tells that the others are not.
  Future<void> signOut({bool everywhere = false});
}
