import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/backend/session_storage.dart';

import 'support/console.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  // The real plugin runs; only its Android or iOS half is replaced.
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('phones use the encrypted storage, the web and tests the default', () {
    SecureSessionStorage? on(TargetPlatform platform, {bool isWeb = false}) =>
        sessionStorageFor(platform, isWeb: isWeb) as SecureSessionStorage?;

    expect(on(TargetPlatform.android), isNotNull);
    expect(on(TargetPlatform.iOS), isNotNull);
    // Null means: the default of supabase_flutter.
    expect(on(TargetPlatform.android, isWeb: true), isNull);
    expect(on(TargetPlatform.iOS, isWeb: true), isNull);
    expect(on(TargetPlatform.windows), isNull);
  });

  test('saves, reads and removes one entry', () async {
    final saved = <Object?, Object?>{'something else': 'stays'};
    messenger.setMockMethodCallHandler(channel, (call) async {
      final arguments = call.arguments as Map<Object?, Object?>;
      final key = arguments['key'];
      switch (call.method) {
        case 'read':
          return saved[key];
        case 'write':
          saved[key] = arguments['value'];
        case 'delete':
          saved.remove(key);
        default:
          fail('Unexpected ${call.method}');
      }
      return null;
    });
    const storage = SecureSessionStorage();
    await storage.initialize();

    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);

    await storage.persistSession('first');
    await storage.persistSession('second');
    expect(await storage.hasAccessToken(), isTrue);
    expect(await storage.accessToken(), 'second');
    expect(saved, hasLength(2));

    await storage.removePersistedSession();
    expect(saved, {'something else': 'stays'});
  });

  test('an iPhone keeps the entry on this device', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final options = <String, Map<Object?, Object?>>{};
    messenger.setMockMethodCallHandler(channel, (call) async {
      final arguments = call.arguments as Map<Object?, Object?>;
      options[call.method] = arguments['options']! as Map<Object?, Object?>;
      return null;
    });
    const storage = SecureSessionStorage();

    await storage.accessToken();
    await storage.persistSession('session');
    await storage.removePersistedSession();

    expect(options.keys, unorderedEquals(['read', 'write', 'delete']));
    for (final option in options.values) {
      expect(option['accessibility'], 'first_unlock_this_device');
      expect(option['synchronizable'], 'false');
    }
  });

  test('an error of the plugin means no session, and nothing else', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      throw PlatformException(
        code: 'Exception encountered',
        message: 'cannot read the session of ana@example.com',
      );
    });
    const storage = SecureSessionStorage();

    final console = await consoleOf(() async {
      await storage.initialize();
      expect(await storage.hasAccessToken(), isFalse);
      expect(await storage.accessToken(), isNull);
      await storage.persistSession('session of ana@example.com');
      await storage.removePersistedSession();
    });

    expect(calls, ['read', 'read', 'write', 'delete']);
    expect(
      'The secure storage failed [PlatformException]'.allMatches(console),
      hasLength(4),
    );
    expect(console, isNot(contains('ana')));
  });

  test('a phone without the plugin starts without a session', () async {
    // No handler: every call throws a MissingPluginException.
    final console = await consoleOf(
      () async =>
          expect(await const SecureSessionStorage().hasAccessToken(), isFalse),
    );

    expect(console, contains('[MissingPluginException]'));
  });
}
