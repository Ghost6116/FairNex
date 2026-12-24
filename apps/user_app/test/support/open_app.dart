import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/core/db/database_store.dart';
import 'package:user_app/core/l10n/app_language.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';
import 'package:user_app/main.dart';

import 'auth_device.dart';
import 'fake_auth_repository.dart';
import 'fake_sync_server.dart';
import 'memory_databases.dart';

/// Opens the real app at [url] in a window of [size] logical pixels, with a fake sign-in, databases in the
/// memory and a fake server.
///
/// Without [auth] somebody is signed in, and without [server] everybody has filled in their profile.
/// [preferences] are the small notes that the device has saved.
Future<void> openApp(
  WidgetTester tester, {
  String url = '/',
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  AuthRepository? auth,
  DatabaseStore? databases,
  FakeSyncServer? server,
  Map<String, String>? preferences,
  List<Override> overrides = const [],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher
    ..defaultRouteNameTestValue = url
    ..localesTestValue = [locale]
    ..textScaleFactorTestValue = textScale
    ..platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  final language = await LanguageStore.open(FakePreferences(preferences ?? {}));
  final account =
      auth ?? FakeAuthRepository(const SignedIn('fake-user', canSync: true));
  final serverOrDefault =
      server ??
      (FakeSyncServer()
        // Whoever signs in while the test runs.
        ..setUpProfile('fake-user')
        ..setUpProfile(switch (account.current) {
          SignedIn(:final userId) => userId,
          SignedOut() => 'fake-user',
        }));
  await tester.pumpWidget(
    buildApp(
      overrides: [
        authRepositoryProvider.overrideWithValue(account),
        databaseStoreProvider.overrideWithValue(databases ?? MemoryDatabases()),
        serverOrDefault.override,
        languageStoreProvider.overrideWithValue(language),
        ...overrides,
      ],
    ),
  );
  await tester.pumpAndSettle();
}

/// The address of the open page.
String currentUrl(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .routerDelegate
        .currentConfiguration
        .uri
        .toString();
