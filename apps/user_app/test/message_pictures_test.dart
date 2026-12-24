import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/start/start_problem_app.dart';
import 'package:user_app/core/sync/sync_failure.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';

import 'support/fake_auth_repository.dart';
import 'support/fake_sync_server.dart';
import 'support/open_app.dart';
import 'support/pictures.dart';

/// Draws the pages that are not in Figma, with the real fonts: the waiting page, "FairNex cannot start"
/// and the notes after a sign-out. The pictures are only saved on request, see [savePicture].
void main() {
  setUpAll(prepareForPictures);

  for (final (device, size, brightness, language, textScale) in const [
    ('phone', Size(390, 844), Brightness.light, 'en', 1.0),
    ('phone', Size(390, 844), Brightness.dark, 'de', 1.0),
    ('desktop', Size(1440, 960), Brightness.light, 'de', 1.0),
    ('desktop', Size(1440, 960), Brightness.dark, 'en', 1.0),
    ('small', Size(320, 640), Brightness.light, 'de', 2.0),
  ]) {
    final suffix = '$device-${brightness.name}-$language';

    Future<void> open(
      WidgetTester tester, {
      FakeAuthRepository? auth,
      FakeSyncServer? server,
    }) => openApp(
      tester,
      auth: auth,
      server: server,
      size: size,
      brightness: brightness,
      locale: Locale(language),
      textScale: textScale,
    );

    testWidgets('the waiting page, $suffix', (tester) async {
      for (final problem in [
        null,
        SyncProblem.offline,
        SyncProblem.later,
        SyncProblem.signInAgain,
        SyncProblem.accountDisabled,
      ]) {
        final server = FakeSyncServer()..problem = problem;
        if (problem == null) server.answer = Completer<void>().future;
        await open(tester, server: server);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        await savePicture(
          tester,
          'waiting-${problem?.name ?? 'loading'}-$suffix',
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the welcome page after a sign-out, $suffix', (tester) async {
      for (final leftover in [LeftoverData.inUse, LeftoverData.notDeleted]) {
        await open(tester, auth: FakeAuthRepository()..leftover = leftover);
        await savePicture(tester, 'left-${leftover.name}-$suffix');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('"FairNex cannot start", $suffix', (tester) async {
      // For the size and the colours.
      await open(tester);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authRepositoryProvider.overrideWithValue(
              FakeAuthRepository(const SignedIn('fake-user', canSync: true)),
            ),
          ],
          child: StartProblemApp(locale: Locale(language), canSignOut: true),
        ),
      );
      await tester.pumpAndSettle();
      await savePicture(tester, 'start-problem-$suffix');
    });
  }
}
