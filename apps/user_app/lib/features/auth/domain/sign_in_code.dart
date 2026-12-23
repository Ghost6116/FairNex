/// Facts about the code in the sign-in mail. They have to match the settings of the server.
abstract final class SignInCode {
  /// Number of digits.
  static const int length = 8;

  /// How long an address has to wait for its next mail.
  ///
  /// This is what a hosted Supabase does unless told otherwise. The local one sends a mail every second,
  /// so that tests need not wait.
  static const Duration waitForNext = Duration(seconds: 60);
}
