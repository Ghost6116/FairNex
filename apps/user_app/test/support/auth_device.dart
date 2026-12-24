import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/backend/backend_http_client.dart';
import 'package:user_app/features/auth/data/account_note_store.dart';
import 'package:user_app/features/auth/data/supabase_auth_repository.dart';

import 'fake_auth_server.dart';

/// The note who uses the device, in the form in which it is saved.
String noteOf(
  String? userId, {
  List<String> toEmpty = const [],
  bool isEndedByServer = false,
}) => jsonEncode({
  'user': userId,
  'to_empty': toEmpty,
  if (isEndedByServer) 'ended': true,
});

/// A test in which waiting takes no time.
void testOnDevice(String name, Future<void> Function(AuthDevice device) body) =>
    test(name, () {
      fakeAsync((async) {
        final device = AuthDevice();
        var isDone = false;
        Object? error;
        StackTrace? stackTrace;
        body(device)
            .then(
              (_) {},
              onError: (Object e, StackTrace s) {
                error = e;
                stackTrace = s;
              },
            )
            .whenComplete(() => isDone = true);
        while (!isDone && async.elapsed < const Duration(minutes: 5)) {
          async.elapse(const Duration(milliseconds: 50));
        }
        device.stop();
        if (error != null) Error.throwWithStackTrace(error!, stackTrace!);
        expect(isDone, isTrue, reason: 'The test waits for something');
      });
    });

/// A phone or a browser. What it has saved survives [stop] and a new [start].
class AuthDevice {
  final server = FakeAuthServer();

  /// The small notes, by key.
  final preferences = <String, String>{};

  /// What supabase_flutter saves: the session as JSON.
  String? savedSession;

  /// What happened to the saved data, in order.
  final steps = <String>[];

  /// Called when the local data of a user id is emptied.
  Future<void> Function(String userId)? onEmpty;

  /// Called before a note is written. Tests stop the app here.
  Future<void> Function()? onWriteNote;

  /// Called before a note is read. Tests let it fail here.
  void Function()? onReadNote;

  _Run? _run;

  GoTrueClient get auth => _run!.auth;

  /// The note as it is saved. Null: there never was one.
  String? get note => preferences.values.singleOrNull;

  /// Saves the note like another tab does.
  Future<void> writeNote(
    String? userId, {
    Set<String> toEmpty = const {},
    bool isEndedByServer = false,
  }) => AccountNoteStore(FakePreferences(preferences)).update(
    (_) => AccountNote(
      userId: userId,
      toEmpty: toEmpty,
      isEndedByServer: isEndedByServer,
    ),
  );

  /// The ids whose local data was emptied.
  List<String> get emptied => [
    for (final step in steps)
      if (step.startsWith('empty ')) step.substring('empty '.length),
  ];

  /// Starts the app. The auth client is the real one; the steps around it are those of
  /// `SupabaseAuth` in supabase_flutter, which needs a real isolate and so real time.
  Future<SupabaseAuthRepository> start() async {
    final http = BackendHttpClient(server.client);
    final auth = GoTrueClient(
      url: '$fakeServerUrl/auth/v1',
      httpClient: http,
      asyncStorage: _MemoryStorage(),
    );
    final run = _run = _Run(auth);

    auth.onAuthStateChange.listen((data) {
      if (data.session case final session?) {
        savedSession = jsonEncode(session.toJson());
      } else if (data.event == AuthChangeEvent.signedOut) {
        savedSession = null;
        steps.add('forget the session');
      }
    }, onError: (Object _) {});
    if (savedSession case final saved?) {
      await auth.setInitialSession(saved);
      unawaited(
        auth.recoverSession(saved).then<void>((_) {}, onError: (Object _) {}),
      );
    }

    return run.repository = await SupabaseAuthRepository.open(
      auth: auth,
      endedSessions: http.endedSessions,
      notes: AccountNoteStore(
        FakePreferences(
          preferences,
          onRead: () => onReadNote?.call(),
          before: () => run.whileAlive(() => onWriteNote?.call()),
          after: () => steps.add('note $note'),
        ),
      ),
      emptyLocalData: (userId) => run.whileAlive(() async {
        await onEmpty?.call(userId);
        steps.add('empty $userId');
      }),
    );
  }

  /// Ends the app at once, like a phone that needs the memory.
  void stop() {
    _run?.stop();
    _run = null;
  }
}

class _Run {
  _Run(this.auth);

  final GoTrueClient auth;
  SupabaseAuthRepository? repository;
  var _isAlive = true;

  /// A stopped app never gets an answer and does nothing more.
  Future<void> whileAlive(FutureOr<void>? Function() action) async {
    if (_isAlive) await action();
    if (!_isAlive) await Completer<void>().future;
  }

  void stop() {
    _isAlive = false;
    auth.dispose();
    repository?.dispose();
  }
}

/// Makes the storage of the packages work in a test, empty like on a new device.
void emptyStorage() {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
}

/// Small notes in the memory. Every other method of the real class fails.
class FakePreferences extends Fake implements SharedPreferencesAsync {
  FakePreferences(this.values, {this.onRead, this.before, this.after});

  final Map<String, String> values;
  final void Function()? onRead;
  final Future<void> Function()? before;
  final void Function()? after;

  @override
  Future<String?> getString(String key) async {
    onRead?.call();
    return values[key];
  }

  @override
  Future<void> setString(String key, String value) async {
    await before?.call();
    values[key] = value;
    after?.call();
  }

  @override
  Future<void> remove(String key) async {
    await before?.call();
    values.remove(key);
    after?.call();
  }
}

class _MemoryStorage extends GotrueAsyncStorage {
  final _values = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _values[key];

  @override
  Future<void> setItem({required String key, required String value}) async =>
      _values[key] = value;

  @override
  Future<void> removeItem({required String key}) async => _values.remove(key);
}
