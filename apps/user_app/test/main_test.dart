import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/router/app_router.dart';
import 'package:user_app/features/groups/presentation/groups_screen.dart';
import 'package:user_app/main.dart' as app;

import 'support/open_app.dart';

void main() {
  testWidgets('main() starts the app', (tester) async {
    app.main();
    await tester.pumpAndSettle();

    expect(find.byType(GroupsScreen), findsOneWidget);
  });

  // Tests cannot run as a release build, where these two do their work. So this reads the source.
  test('main() checks the address and logs errors without their message', () {
    final source = File('lib/main.dart')
        .readAsStringSync()
        .replaceAll(RegExp('//.*'), '');

    expect(
      source,
      contains(
        'checkSupabaseUrl(AppConfig.supabaseUrl, isRelease: kReleaseMode);',
      ),
    );
    expect(source, contains('runWithErrorLog(_start);'));
  });

  testWidgets('a test can replace a part of the app', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const Text('fake')),
      ],
    );
    addTearDown(router.dispose);

    await openApp(
      tester,
      overrides: [appRouterProvider.overrideWithValue(router)],
    );

    expect(find.text('fake'), findsOneWidget);
  });
}
