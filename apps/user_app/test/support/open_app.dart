import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/db/database_providers.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';
import 'package:user_app/main.dart';

import 'fake_auth_repository.dart';
import 'fake_sync_server.dart';
import 'memory_databases.dart';

/// Opens the real app at [url] in a window of [size] logical pixels, with a fake sign-in, databases in the
/// memory and a fake server.
Future<void> openApp(
  WidgetTester tester, {
  String url = '/',
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  AuthRepository? auth,
  MemoryDatabases? databases,
  FakeSyncServer? server,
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

  await tester.pumpWidget(
    buildApp(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth ?? FakeAuthRepository()),
        databaseStoreProvider.overrideWithValue(databases ?? MemoryDatabases()),
        (server ?? FakeSyncServer()).override,
        ...overrides,
      ],
    ),
  );
  await tester.pumpAndSettle();
}
