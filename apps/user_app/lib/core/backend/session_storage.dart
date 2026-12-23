import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/log/app_log.dart';

/// Where the session is saved on [platform]. Null means: the default of supabase_flutter.
///
/// In a browser the key would lie next to the encrypted session, so it stays with the default there.
LocalStorage? sessionStorageFor(
  TargetPlatform platform, {
  required bool isWeb,
}) => switch (platform) {
  TargetPlatform.android ||
  TargetPlatform.iOS when !isWeb => const SecureSessionStorage(),
  _ => null,
};

/// Saves the session encrypted, with a key in the Android Keystore or in the iOS Keychain.
///
/// An error means that there is no session. The person signs in again, and no other data is touched.
class SecureSessionStorage extends LocalStorage {
  /// Creates the storage.
  const SecureSessionStorage();

  static const _key = 'session';

  /// The defaults for Android are what the package recommends. When its key is lost, it deletes its own
  /// entries and starts again. That is fine as long as only the session is in there.
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      // Readable after the first unlock, for a sync in the background. Never copied to another device.
      accessibility: KeychainAccessibility.first_unlock_this_device,
      synchronizable: false,
    ),
  );

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;

  @override
  Future<String?> accessToken() => _try(() => _storage.read(key: _key));

  @override
  Future<void> persistSession(String persistSessionString) =>
      _try(() => _storage.write(key: _key, value: persistSessionString));

  @override
  Future<void> removePersistedSession() =>
      _try(() => _storage.delete(key: _key));

  Future<T?> _try<T>(Future<T?> Function() action) async {
    try {
      return await action();
    } catch (error, stackTrace) {
      logProblem(
        'The secure storage failed',
        code: '${error.runtimeType}',
        stackTrace: stackTrace,
      );
      return null;
    }
  }
}
