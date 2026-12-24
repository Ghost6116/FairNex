/// Why a step of the sign-in or the sign-out did not work.
enum SignInProblem {
  /// The server did not answer.
  offline,

  /// This is not an email address, or the server does not accept it.
  invalidEmail,

  /// The code is wrong, too old or already used. The server does not tell which.
  wrongOrExpiredCode,

  /// The person has to wait before the next try.
  tooManyRequests,

  /// The code is right, but somebody else is still signed in on this device.
  anotherPerson,

  /// Anything else.
  unknown,
}

/// The only error that an `AuthRepository` throws.
///
/// It never carries the email address, the code or the text of the original error.
class SignInFailure implements Exception {
  const SignInFailure(this.problem);

  final SignInProblem problem;

  @override
  String toString() => 'SignInFailure(${problem.name})';
}
