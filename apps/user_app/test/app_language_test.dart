import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/l10n/app_language.dart';

import 'support/auth_device.dart';
import 'support/console.dart';

void main() {
  late Map<String, String> saved;

  setUp(() => saved = {});

  /// Starts the app with what the device has saved.
  Future<ProviderContainer> start({
    void Function()? onRead,
    Future<void> Function()? onWrite,
  }) async => ProviderContainer.test(
    overrides: [
      languageStoreProvider.overrideWithValue(
        await LanguageStore.open(
          FakePreferences(saved, onRead: onRead, before: onWrite),
        ),
      ),
    ],
  );

  test('a new device has no choice: the app speaks its language', () async {
    final app = await start();

    expect(app.read(appLanguageProvider), isNull);
    expect(saved, isEmpty);
  });

  test('a choice counts at once and after a restart', () async {
    var app = await start();
    app.read(appLanguageProvider.notifier).choose(const Locale('de'));
    expect(app.read(appLanguageProvider), const Locale('de'));
    await pumpEventQueue();

    app = await start();
    expect(app.read(appLanguageProvider), const Locale('de'));
  });

  test('null goes back to the language of the device', () async {
    saved['language'] = 'de';
    var app = await start();

    app.read(appLanguageProvider.notifier).choose(null);
    expect(app.read(appLanguageProvider), isNull);
    await pumpEventQueue();

    app = await start();
    expect(app.read(appLanguageProvider), isNull);
    expect(saved, isEmpty);
  });

  test('a saved language that the app does not have is no choice', () async {
    saved['language'] = 'xx';

    expect((await start()).read(appLanguageProvider), isNull);
  });

  test('the app also starts when the choice cannot be read', () async {
    late ProviderContainer app;
    final console = await consoleOf(() async {
      app = await start(onRead: () => throw StateError('broken'));
    });

    expect(app.read(appLanguageProvider), isNull);
    expect(console, contains('could not be read or saved [StateError]'));
  });

  test('a choice that cannot be saved still counts until the end', () async {
    final app = await start(onWrite: () => throw StateError('full'));
    final console = await consoleOf(
      () => app.read(appLanguageProvider.notifier).choose(const Locale('de')),
    );

    expect(app.read(appLanguageProvider), const Locale('de'));
    expect(console, contains('could not be read or saved [StateError]'));
  });
}
