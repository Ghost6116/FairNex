import 'package:app_ui/app_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';

void main() {
  setUpAll(loadBundledFont);

  final field = find.byType(TextField);
  final button = find.byType(FilledButton);

  /// Shows a page like the ones of the sign-in, with the longest texts we expect.
  Future<void> show(
    WidgetTester tester,
    Size size, {
    bool isBusy = false,
    VoidCallback? onPressed,
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: Scaffold(
          appBar: AppBar(leading: const BackButton()),
          body: FormFrame(
            footer: ProgressButton(
              label: 'Bestätigungscode per E-Mail senden',
              busyLabel: 'Der Bestätigungscode wird gesendet',
              isBusy: isBusy,
              onPressed: onPressed ?? () {},
              icon: AppIcons.mail,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.listGap,
              children: [
                Text(
                  'Wie lautet deine E-Mail-Adresse?',
                  style: AppTheme.light.textTheme.headlineSmall,
                ),
                const LabeledField(
                  label: 'E-Mail-Adresse',
                  hintText: 'name@example.com',
                  errorText: 'Diese E-Mail-Adresse funktioniert nicht. Prüfe sie und versuche es noch einmal.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('on a phone: 24 px at the sides, the button at the bottom', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    await show(tester, const Size(390, 844));

    expect(tester.getRect(field).left, 24);
    expect(tester.getRect(field).right, 390 - 24);
    expect(tester.getRect(button).left, 24);
    expect(tester.getRect(button).bottom, 844 - 34 - 16);
    expect(
      tester.getRect(find.textContaining('Wie lautet')).top,
      47 + AppSizes.appBar + 8,
    );
    // Nothing to scroll: the page fits.
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scroll.position.maxScrollExtent, 0);
  });

  for (final width in [600.0, 1024.0]) {
    testWidgets('on a tablet of $width px it stays in the middle', (
      tester,
    ) async {
      await show(tester, Size(width, 1000));

      for (final part in [field, button]) {
        expect(tester.getSize(part).width, FormFrame.maxWidth);
        expect(tester.getCenter(part).dx, width / 2);
      }
    });
  }

  testWidgets('a Center in the frame puts its content in the middle', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FormFrame(
            footer: SizedBox(height: 100),
            child: Center(child: Text('Logo')),
          ),
        ),
      ),
    );

    expect(
      tester.getCenter(find.text('Logo')).dy,
      (8 + 844 - 16 - 100 - AppSpacing.sectionGap) / 2,
    );
  });

  testWidgets('the keyboard covers neither the field nor the button', (
    tester,
  ) async {
    var presses = 0;
    const keyboard = 336.0;
    // Low enough that the page has to scroll once the keyboard is open.
    const size = Size(360, 560);
    await show(tester, size, onPressed: () => presses++);

    await tester.tap(field);
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(field).bottom,
      lessThanOrEqualTo(size.height - keyboard),
    );

    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(button).bottom,
      lessThanOrEqualTo(size.height - keyboard),
    );
    await tester.tap(button);
    expect(presses, 1);
  });

  for (final (name, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
  ]) {
    for (final size in const [
      Size(320, 640),
      Size(390, 844),
      Size(740, 320), // a small phone on its side
      Size(1024, 768),
    ]) {
      for (final isBusy in [false, true]) {
        testWidgets(
          'fits at 200% text on $size, $name${isBusy ? ', busy' : ''}',
          (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = 2;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );

            // An overflow makes the test fail by itself.
            await show(tester, size, isBusy: isBusy, theme: theme);

            // Long texts wrap instead of ending in "…". Only the example in the empty field may.
            for (final text in tester.renderObjectList<RenderParagraph>(
              find.byType(RichText),
            )) {
              if (text.text.toPlainText() == 'name@example.com') continue;
              expect(text.didExceedMaxLines, isFalse);
            }
            await tester.ensureVisible(button);
            await tester.pump();
            final area = tester.getRect(button);
            final label = tester.getRect(
              find.textContaining('Bestätigungscode'),
            );
            expect(area.expandToInclude(label), area);
          },
        );
      }
    }
  }
}
