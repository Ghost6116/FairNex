import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';

void main() {
  setUpAll(loadBundledFont);

  const label = 'Code per E-Mail senden';
  const busyLabel = 'Der Code wird gesendet';
  final button = find.byType(FilledButton);
  final ring = find.byType(CircularProgressIndicator);

  Future<void> show(
    WidgetTester tester, {
    required bool isBusy,
    VoidCallback? onPressed,
    ThemeData? theme,
    IconData? icon = AppIcons.mail,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      home: Scaffold(
        body: Center(
          child: ProgressButton(
            label: label,
            busyLabel: busyLabel,
            isBusy: isBusy,
            onPressed: onPressed ?? () {},
            icon: icon,
          ),
        ),
      ),
    ),
  );

  testWidgets('shows a ring in the middle and keeps its size', (tester) async {
    for (final icon in [AppIcons.mail, null]) {
      await show(tester, isBusy: false, icon: icon);
      final before = tester.getRect(button);
      expect(ring, findsNothing);

      await show(tester, isBusy: true, icon: icon);
      expect(tester.getRect(button), before);
      expect(tester.getCenter(ring), offsetMoreOrLessEquals(before.center));
      expect(
        tester.widget<Visibility>(find.byType(Visibility)).visible,
        isFalse,
      );

      await show(tester, isBusy: false, icon: icon);
      expect(tester.getRect(button), before);
      expect(ring, findsNothing);
    }
  });

  testWidgets('takes no taps and no Enter key while it works', (tester) async {
    var presses = 0;
    await show(tester, isBusy: false, onPressed: () => presses++);
    await tester.tap(button);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(presses, 2);

    await show(tester, isBusy: true, onPressed: () => presses++);
    await tester.tap(button);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(presses, 2);
  });

  testWidgets('tells screen readers that it works', (tester) async {
    final handle = tester.ensureSemantics();

    await show(tester, isBusy: false);
    expect(
      tester.getSemantics(button),
      isSemantics(
        label: label,
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
        isLiveRegion: false,
      ),
    );

    await show(tester, isBusy: true);
    expect(
      tester.getSemantics(button),
      isSemantics(
        label: busyLabel,
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
        hasTapAction: false,
        isLiveRegion: true,
      ),
    );
    handle.dispose();
  });

  for (final (name, theme, colors) in [
    ('light', AppTheme.light, AppColors.light),
    ('dark', AppTheme.dark, AppColors.dark),
  ]) {
    testWidgets('does not look switched off while it works, $name', (
      tester,
    ) async {
      await show(tester, isBusy: true, theme: theme);
      // The button blends into its colour after a change of state.
      await tester.pump(const Duration(seconds: 1));

      final surface = tester.widget<Material>(
        find.descendant(of: button, matching: find.byType(Material)),
      );
      expect(surface.color, colors.primary);
      expect(
        tester.widget<CircularProgressIndicator>(ring).color,
        colors.onPrimary,
      );
    });
  }
}
