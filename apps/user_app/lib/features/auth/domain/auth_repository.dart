import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';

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
  ///
  /// It fails when somebody else uses this device: their data would stay here, and nobody would know. They have
  /// to sign out first.
  Future<void> confirmCode({required String email, required String code});

  /// The person does not want to sign in any more. A code that is still being checked then signs nobody in. A
  /// later [confirmCode] and [signOut] do the same.
  void cancelSignIn();

  /// What could not be deleted after a sign-out. It is right as soon as [signOut] is complete, and it goes back
  /// to [LeftoverData.none] when the data is really gone.
  LeftoverData get leftover;

  /// Every later change of [leftover].
  Stream<LeftoverData> watchLeftover();

  /// Signs this device out, also offline, and empties its local data. When that is impossible right now, for
  /// example because another tab holds the database, [leftover] says so. The app then tries again every few
  /// seconds, and at every start.
  ///
  /// With [everywhere] all other devices are signed out too. If the server did not confirm that, this
  /// device is signed out all the same, and then a `SignInFailure` tells that the others are not.
  Future<void> signOut({bool everywhere = false});
}
