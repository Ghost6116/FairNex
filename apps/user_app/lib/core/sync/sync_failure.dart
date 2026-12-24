/// Why the server did not do what the app asked for, sorted by what the app does next.
enum SyncProblem {
  /// No answer from the server. The app tries again.
  offline,

  /// The server cannot do it right now, or the person has reached the limit of the day. The app tries again.
  later,

  /// The server does not know who is asking.
  signInAgain,

  /// The account is disabled or deleted.
  accountDisabled,

  /// The server does not accept this change, and would not accept it later either.
  rejected,

  /// An error that the app does not know. It tries again, but not forever.
  unknown,
}

/// The only error that a `SyncApi` throws. It never carries the text of the original error, which can hold
/// names and amounts.
class SyncFailure implements Exception {
  const SyncFailure(this.problem, this.code);

  /// The answer has another form than this app expects.
  const SyncFailure.unknownAnswer()
    : this(SyncProblem.unknown, unknownAnswerCode);

  /// Sorts an error of the server. [code] is the SQLSTATE or the code of PostgREST. When the answer has none,
  /// it is the HTTP status.
  ///
  /// The rules are in docs/decisions/0004-sync-and-write-path.md, "Rules for the app", 4.
  factory SyncFailure.ofServer(String code, String message) {
    // Only our own functions use PT codes. Their message is a key, never data.
    final isOurs = code.startsWith('PT') && _key.hasMatch(message);
    return SyncFailure(switch (code) {
      '42501' || '401' || 'PT401' => SyncProblem.signInAgain,
      'PT403' when message == 'account_disabled' => SyncProblem.accountDisabled,
      '408' || '429' || 'PT429' => SyncProblem.later,
      _ when _isStatus.hasMatch(code) => switch (code[0]) {
        // The page of a hotel or an airport that wants a sign-in first. It does not come from our server.
        '2' || '3' => SyncProblem.offline,
        '5' => SyncProblem.later,
        _ => SyncProblem.unknown,
      },
      _ when code.startsWith('PGRST30') => SyncProblem.signInAgain,
      _ when code.startsWith('PGRST00') => SyncProblem.later,
      // The server does not have the schema or the function: somebody has set it up wrongly.
      'PGRST106' || 'PGRST202' => SyncProblem.later,
      // PT5: the server is being worked on. An app from before must not give its changes up then.
      _ when code.startsWith(RegExp('40|53|57|PT5')) => SyncProblem.later,
      _ when code.startsWith(RegExp('PT4|22|23')) => SyncProblem.rejected,
      _ => SyncProblem.unknown,
    }, isOurs ? message : code);
  }

  static const unknownAnswerCode = 'unknown_answer';

  static final _key = RegExp(r'^[a-z_]+$');
  static final _isStatus = RegExp(r'^\d{3}$');

  final SyncProblem problem;

  /// The key of our server, for example `invalid_payload`, or else the code of the error.
  final String code;

  @override
  String toString() => 'SyncFailure(${problem.name}, $code)';
}
