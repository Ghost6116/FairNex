import 'package:app_ui/app_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';
import 'support/show.dart';

void main() {
  setUpAll(loadBundledFont);

  for (final (name, theme, colors) in [
    ('light', AppTheme.light, AppColors.light),
    ('dark', AppTheme.dark, AppColors.dark),
  ]) {
    testWidgets('every tone has colours of its own, $name', (tester) async {
      for (final (tone, background, title, line) in [
        (
          StatusTone.positive,
          colors.positiveContainer,
          colors.positive,
          colors.positive,
        ),
        (
          StatusTone.negative,
          colors.negativeContainer,
          colors.negative,
          colors.negative,
        ),
        (
          StatusTone.neutral,
          colors.muted,
          colors.textPrimary,
          colors.textSecondary,
        ),
        (
          StatusTone.info,
          colors.primaryContainer,
          colors.onContainer,
          colors.primary,
        ),
      ]) {
        await show(
          tester,
          Column(
            children: [
              StatusCard(icon: AppIcons.info, title: 'Titel', tone: tone),
              StatusLine(icon: AppIcons.check, text: 'Zeile', tone: tone),
            ],
          ),
          theme: theme,
        );
        final card = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byType(StatusCard),
            matching: find.byType(DecoratedBox),
          ),
        );

        expect((card.decoration as BoxDecoration).color, background);
        expect(tester.widget<Text>(find.text('Titel')).style!.color, title);
        expect(tester.widget<Icon>(find.byIcon(AppIcons.info)).color, title);
        expect(tester.widget<Icon>(find.byIcon(AppIcons.check)).color, line);
        expect(
          tester.widget<Text>(find.text('Zeile')).style!.color,
          colors.textSecondary,
        );
      }
    });
  }

  testWidgets(
    'a card with long texts and two buttons fits at 320 px and 200%',
    (tester) async {
      await show(
        tester,
        Builder(
          builder: (context) => StatusCard(
            icon: AppIcons.warning,
            title: 'Nicht für die anderen gespeichert',
            text: 'Der Server nimmt deinen neuen Namen nicht an.',
            tone: StatusTone.negative,
            actions: [
              for (final label in ['Erneut versuchen', 'Verwerfen'])
                OutlinedButton(
                  onPressed: () {},
                  style: AppButtonStyles.small(context),
                  child: Text(label),
                ),
            ],
          ),
        ),
        size: const Size(320, 800),
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
      // The second button had no room next to the first.
      expect(
        tester.getRect(find.text('Verwerfen')).top,
        greaterThan(tester.getRect(find.text('Erneut versuchen')).bottom),
      );
    },
  );

  testWidgets('the icon stays in the middle of the first line', (tester) async {
    const long = 'Alle Änderungen sind mit deinen anderen Geräten abgeglichen';
    for (final textScale in [1.0, 2.0]) {
      await show(
        tester,
        const Column(
          children: [
            StatusCard(
              icon: AppIcons.info,
              title: long,
              tone: StatusTone.neutral,
            ),
            StatusLine(
              icon: AppIcons.check,
              text: long,
              tone: StatusTone.positive,
            ),
          ],
        ),
        textScale: textScale,
      );

      for (final (icon, text) in [
        (AppIcons.info, find.text(long).first),
        (AppIcons.check, find.text(long).last),
      ]) {
        final style = tester.widget<Text>(text).style!;
        final line = style.fontSize! * style.height! * textScale;
        final rect = tester.getRect(text);
        expect(rect.height, greaterThan(line), reason: 'more than one line');
        expect(
          tester.getCenter(find.byIcon(icon)).dy,
          moreOrLessEquals(rect.top + line / 2, epsilon: 1.1),
        );
      }
    }
  });
}
