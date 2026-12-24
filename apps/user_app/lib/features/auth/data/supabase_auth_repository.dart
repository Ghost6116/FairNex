import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/features/auth/data/account_note_store.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';

/// Signs in with Supabase Auth.
///
/// The note on the device decides who is signed in. The session only decides whether that person can
/// sync, and it counts only when it belongs to the same person.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository._(
    this._auth,
    this._notes,
    this._emptyLocalData,
    Stream<String> endedSessions,
  ) {
    _endedSessions = endedSessions.listen(_onSessionEnded);
  }

  /// Begins to finish interrupted sign-outs, finds out who uses this device and then watches the session.
  ///
  /// Call it right after the start of [auth]. [endedSessions] are the refresh tokens of sessions that
  /// the server has ended. [emptyLocalData] empties what the device has stored for a user id.
  /// Fails when the device cannot say who uses it.
  static Future<SupabaseAuthRepository> open({
    required GoTrueClient auth,
    required Stream<String> endedSessions,
    required AccountNoteStore notes,
    required Future<void> Function(String userId) emptyLocalData,
  }) async {
    final repository = SupabaseAuthRepository._(
      auth,
      notes,
      emptyLocalData,
      endedSessions,
    );
    await repository._start();
    return repository;
  }

  /// How long another tab needs at most between its new session and its note.
  static const _noteDelay = Duration(seconds: 1);

  /// The pause before the next try to delete what is left of a signed-out person.
  static const _emptyingPause = Duration(seconds: 5);

  /// How long a session stays that nobody uses. A sign-in or a sign-out in another tab is over by then.
  static const _unusedLimit = Duration(minutes: 1);

  final GoTrueClient _auth;
  final AccountNoteStore _notes;
  final Future<void> Function(String userId) _emptyLocalData;

  AccountState? _current;
  final _changes = StreamController<AccountState>.broadcast();
  final _emptying = <String, Future<void>>{};

  /// What the last try could not delete, by user id.
  final _leftovers = <String, LeftoverData>{};
  final _leftoverChanges = StreamController<LeftoverData>.broadcast();
  Timer? _nextEmptying;

  /// The last session of the person who uses the device. One of somebody else does not replace it.
  Session? _ownSession;

  /// Rises when the code that is being checked must not sign in any more.
  var _signIn = 0;

  late final StreamSubscription<String> _endedSessions;
  StreamSubscription<AuthState>? _sessionChanges;
  AppLifecycleListener? _lifecycle;
  Timer? _secondLook;
  Timer? _unusedSession;

  @override
  AccountState get current => _current!;

  @override
  Stream<AccountState> watch() => _changes.stream;

  // When there are two reasons, the one that the person can do something about.
  @override
  LeftoverData get leftover => _leftovers.containsValue(LeftoverData.inUse)
      ? LeftoverData.inUse
      : _leftovers.values.firstOrNull ?? LeftoverData.none;

  @override
  Stream<LeftoverData> watchLeftover() => _leftoverChanges.stream;

  @override
  String? get email {
    // The session of somebody else can arrive before the note says so.
    final user = _auth.currentUser;
    return user?.id == _current?.userId ? user?.email : null;
  }

  Future<void> _start() async {
    // The app does not wait for it: something may still use the data. The next sign-in of that person does.
    for (final userId in (await _notes.read()).toEmpty) {
      unawaited(_finishSignOut(userId));
    }

    if (_hasForeignSession(await _notes.read())) {
      // Perhaps another tab is signing in right now. If not, the session survived a sign-out or a
      // new installation on an iPhone, or a sign-in was interrupted.
      await Future<void>.delayed(_noteDelay);
      await _lockIf(_hasForeignSession);
      if (_hasForeignSession(await _notes.read())) unawaited(_endSession());
    }
    _show(await _notes.read());

    // Without onError, a lost connection would count as an error that nothing catches. The session
    // stays in that case, so there is nothing to do.
    _sessionChanges = _auth.onAuthStateChange.listen(
      (_) => _onSessionChange(),
      onError: (Object _) {},
    );
    _lifecycle = AppLifecycleListener(onResume: _look);
  }

  bool _hasForeignSession(AccountNote note) {
    final user = _auth.currentUser;
    return user != null && user.id != note.userId;
  }

  /// Other tabs share the session. A sign-in there can arrive before its note, and a sign-out comes
  /// without a reason. So this never signs out at once, which would also sign out the other tab.
  void _onSessionChange() {
    unawaited(_look());
    _secondLook?.cancel();
    _secondLook = Timer(_noteDelay, _look);
  }

  /// Shows what the note says, and does what is still to do. Returns null when the note cannot be read.
  Future<AccountNote?> _look() async {
    try {
      final note = await _notes.read();
      _show(note);
      // The tab in which somebody has signed out may be closed before it has deleted the data.
      for (final userId in note.toEmpty) {
        unawaited(_finishSignOut(userId));
      }
      _watchUnusedSession(note);
      return note;
    } catch (error, stackTrace) {
      logProblem(
        'The note who uses this device could not be read',
        code: '${error.runtimeType}',
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Ends the session if nobody uses the device now and in a while. A tab can leave one behind that is closed
  /// in the middle of a sign-out, or that renews the session at that moment.
  void _watchUnusedSession(AccountNote note) {
    final session = _auth.currentSession;
    if (note.userId != null || session == null) return;
    _unusedSession ??= Timer(_unusedLimit, () async {
      _unusedSession = null;
      final note = await _look();
      final isSame = _auth.currentSession?.refreshToken == session.refreshToken;
      if (note != null && note.userId == null && isSame) await _endSession();
    });
  }

  void _show(AccountNote note) {
    final session = _auth.currentSession;
    if (session == null || session.user.id == note.userId) {
      _ownSession = session;
    }
    final account = switch (note.userId) {
      final userId? => SignedIn(userId, canSync: session?.user.id == userId),
      null => SignedOut(endedByServer: note.isEndedByServer),
    };
    if (account == _current) return;
    _current = account;
    _changes.add(account);
  }

  Future<void> _onSessionEnded(String refreshToken) async {
    // Read at once: Supabase forgets the session as soon as it has the answer.
    final session = _auth.currentSession;
    if (session == null || session.refreshToken != refreshToken) return;
    final userId = session.user.id;
    await _lockIf((note) => note.userId == userId, endedByServer: true);
  }

  /// Signs the person out without a mark: their data stays for their next sign-in.
  Future<void> _lockIf(
    bool Function(AccountNote note) condition, {
    bool endedByServer = false,
  }) async {
    try {
      final note = await _notes.update(
        (note) => condition(note)
            ? note.locked(isEndedByServer: endedByServer)
            : note,
      );
      _show(note);
    } catch (error, stackTrace) {
      logProblem(
        'The note who uses this device could not be saved',
        code: '${error.runtimeType}',
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<void> requestCode(String email) => _withFailures(
    () => _auth.signInWithOtp(email: email.trim(), shouldCreateUser: true),
    whenInvalid: SignInProblem.invalidEmail,
  );

  @override
  Future<void> confirmCode({required String email, required String code}) =>
      _withFailures(() async {
        final signIn = ++_signIn;
        final response = await _auth.verifyOTP(
          email: email.trim(),
          token: code.trim(),
          type: OtpType.email,
        );
        final session = response.session!;
        final userId = session.user.id;
        try {
          // If the last sign-out of this person is not finished, it ends here and not in their new data.
          await _finishSignOut(userId);
          final note = await _notes.update((note) {
            // Checked here, because a sign-out writes the note too.
            if (signIn != _signIn) {
              throw const SignInFailure(SignInProblem.unknown);
            }
            if (note.userId != null && note.userId != userId) {
              throw const SignInFailure(SignInProblem.anotherPerson);
            }
            return note.signedIn(userId);
          });
          _show(note);
          // If the old data is still there, it is no longer left over: it belongs to the person again.
          _noteLeftover(userId, LeftoverData.none);
        } catch (_) {
          await _discard(session);
          rethrow;
        }
      }, whenInvalid: SignInProblem.wrongOrExpiredCode);

  @override
  void cancelSignIn() => _signIn++;

  /// Ends the new [session] of a sign-in that does not count. The library has saved it already, so whoever
  /// uses the device gets their own one back.
  Future<void> _discard(Session session) async {
    final userId = _current?.userId;
    // For the same person, the new one is as good as the old one.
    if (session.user.id == userId) return;

    final own = _ownSession;
    if (own != null && own.user.id == userId) {
      try {
        await _auth.recoverSession(jsonEncode(own.toJson()));
      } catch (error, stackTrace) {
        logProblem(
          'The session could not be put back',
          code: '${error.runtimeType}',
          stackTrace: stackTrace,
        );
      }
    }
    final isSaved = _auth.currentSession?.refreshToken == session.refreshToken;
    await _endSession(other: isSaved ? null : session);
  }

  @override
  Future<void> signOut({bool everywhere = false}) async {
    final account = current;
    if (account is! SignedIn) return;
    final userId = account.userId;
    cancelSignIn();

    // From here on, every start of the app finishes the rest.
    await _withFailures(
      () async => _show(await _notes.update((note) => note.signedOut(userId))),
    );
    // The sign-in page is visible now, so the data must not wait for a server that does not answer.
    final emptying = _finishSignOut(userId);

    SignInFailure? othersStaySignedIn;
    if (everywhere) {
      try {
        await _withFailures(() => _endAllSessions(userId));
      } on SignInFailure catch (failure) {
        othersStaySignedIn = failure;
      }
    }
    final user = _auth.currentUser;
    final now = current;
    // Perhaps the same person has signed in again meanwhile. Then this is their new session.
    final isBack = now is SignedIn && now.userId == userId;
    if (!isBack && (user == null || user.id == userId)) await _endSession();
    await emptying;
    // The other tabs keep the data open until the session is gone. With a slow server that is later than the
    // first try can wait.
    await _finishSignOut(userId);
    if (othersStaySignedIn != null) throw othersStaySignedIn;
  }

  /// Asks the server directly: `signOut` of the library hides when the server refuses.
  Future<void> _endAllSessions(String userId) async {
    final session = await _auth.getSession(); // Renews an expired one.
    if (session?.user.id != userId) {
      throw const SignInFailure(SignInProblem.unknown);
    }
    Future<void> end(Session session) =>
        _auth.admin.signOut(session.accessToken, scope: SignOutScope.global);
    try {
      await end(session!);
    } on AuthException catch (error) {
      // When the clock of the device is behind, an expired session looks valid here.
      final isRefused = const ['401', '403'].contains(error.statusCode);
      final isSame =
          _auth.currentSession?.refreshToken == session!.refreshToken;
      if (!isRefused || !isSame) rethrow;
      final renewed = await _auth.refreshSession();
      await end(renewed.session!);
    }
  }

  /// Ends the session of this device. The device forgets it first, so this also works offline. An [other]
  /// session, which the device does not have any more, ends only at the server.
  Future<void> _endSession({Session? other}) async {
    try {
      await (other == null
          ? _auth.signOut()
          : _auth.admin.signOut(other.accessToken, scope: SignOutScope.local));
    } catch (error, stackTrace) {
      logProblem(
        'The server does not know about a sign-out',
        code: '${error.runtimeType}',
        stackTrace: stackTrace,
      );
    }
  }

  /// Empties the local data of [userId] if a sign-out has left a mark, and removes the mark.
  ///
  /// Whoever asks while that is running waits for the same one. A second one could finish later, in
  /// the new data of the person.
  Future<void> _finishSignOut(String userId) =>
      _emptying[userId] ??= _empty(userId).whenComplete(() {
        _emptying.remove(userId);
      });

  Future<void> _empty(String userId) async {
    try {
      // Without a mark, another tab has done it, or the person has signed in again.
      if ((await _notes.read()).toEmpty.contains(userId)) {
        await _emptyLocalData(userId);
        await _notes.update((note) => note.emptied(userId));
      }
      _noteLeftover(userId, LeftoverData.none);
    } catch (error, stackTrace) {
      // The mark stays, so the next start tries again too. The console needs to know only once.
      if (!_leftovers.containsKey(userId)) {
        logProblem(
          'The data of a signed-out person could not be emptied',
          code: '${error.runtimeType}',
          stackTrace: stackTrace,
        );
      }
      _noteLeftover(
        userId,
        error is TimeoutException
            ? LeftoverData.inUse
            : LeftoverData.notDeleted,
      );
    }
  }

  /// Notes what the last try has left of [userId], and tries again after a pause.
  void _noteLeftover(String userId, LeftoverData result) {
    if (_leftoverChanges.isClosed) return;
    final before = leftover;
    if (result == LeftoverData.none) {
      _leftovers.remove(userId);
    } else {
      _leftovers[userId] = result;
      _nextEmptying?.cancel();
      _nextEmptying = Timer(_emptyingPause, () {
        for (final userId in _leftovers.keys) {
          unawaited(_finishSignOut(userId));
        }
      });
    }
    if (leftover != before) _leftoverChanges.add(leftover);
  }

  /// Turns every error of [action] into a [SignInFailure] without personal data.
  Future<void> _withFailures(
    Future<void> Function() action, {
    SignInProblem whenInvalid = SignInProblem.unknown,
  }) async {
    try {
      await action();
    } on SignInFailure {
      rethrow;
    } catch (error, stackTrace) {
      final problem = switch (error) {
        // Supabase uses this one for every request without an answer. An answer has a status.
        AuthRetryableFetchException(statusCode: null) => SignInProblem.offline,
        AuthException(statusCode: '429') => SignInProblem.tooManyRequests,
        AuthException(code: 'otp_expired') => SignInProblem.wrongOrExpiredCode,
        AuthException(code: 'validation_failed' || 'email_address_invalid') =>
          whenInvalid,
        _ => SignInProblem.unknown,
      };
      Error.throwWithStackTrace(SignInFailure(problem), stackTrace);
    }
  }

  /// Stops watching. Only tests need it: the app keeps the repository until it ends.
  void dispose() {
    _nextEmptying?.cancel();
    unawaited(_leftoverChanges.close());
    unawaited(_endedSessions.cancel());
    unawaited(_sessionChanges?.cancel());
    _lifecycle?.dispose();
    _secondLook?.cancel();
    _unusedSession?.cancel();
    unawaited(_changes.close());
  }
}
