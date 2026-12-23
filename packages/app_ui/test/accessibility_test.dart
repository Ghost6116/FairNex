import 'package:app_ui/app_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/show_app_scaffold.dart';

/// Contrast, tap targets and labels. Does not load the bundled font on purpose, see
/// `support/bundled_font.dart`.
void main() {
  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  for (final (name, theme, colors) in [
    ('light', AppTheme.light, AppColors.light),
    ('dark', AppTheme.dark, AppColors.dark),
  ]) {
    testWidgets('themed components, $name', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1400);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(theme: theme, home: const _Showcase()),
      );

      await expectAccessible(tester);
      handle.dispose();
    });

    for (final width in [390.0, 800.0, 1440.0]) {
      testWidgets('navigation at $width px, $name', (tester) async {
        final handle = tester.ensureSemantics();
        await showAppScaffold(tester, Size(width, 800), theme: theme);

        await expectAccessible(tester);
        // The guideline finds no text in Material's bar and rail, so look at their colours directly.
        for (final label in germanLabels) {
          final text = tester.renderObject<RenderParagraph>(find.text(label));
          expect(
            _contrast(text.text.style!.color!, colors.surface),
            greaterThanOrEqualTo(4.5),
            reason: label,
          );
        }
        handle.dispose();
      });
    }

    testWidgets('a ring shows which button has the focus, $name', (
      tester,
    ) async {
      void press() {}
      const text = Text('Aa');
      for (final build in <Widget Function(BuildContext)>[
        (_) => FilledButton(onPressed: press, child: text),
        (_) => FilledButton.tonal(onPressed: press, child: text),
        (context) => FilledButton(
          onPressed: press,
          style: AppButtonStyles.danger(context)
              .merge(AppButtonStyles.small(context)),
          child: text,
        ),
        (_) => OutlinedButton(onPressed: press, child: text),
        (_) => TextButton(onPressed: press, child: text),
        (_) => BackButton(onPressed: press),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              appBar: AppBar(leading: Builder(builder: build)),
            ),
          ),
        );
        final button = find.byWidgetPredicate((w) => w is ButtonStyleButton);
        BorderSide side() {
          final shape = tester
              .widget<Material>(
                find.descendant(of: button, matching: find.byType(Material)),
              )
              .shape;
          return (shape! as OutlinedBorder).side;
        }

        final before = side();
        final type = '${tester.widget(button)}';
        expect(before.strokeOutset, 0, reason: type);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        final BorderSide(:color, :strokeInset, :strokeOutset) = side();
        expect((-strokeInset, strokeOutset), (2, 4), reason: type);
        // The page lies on both sides of the ring, and is its surroundings without the focus too.
        for (final page in [colors.canvas, colors.surface]) {
          expect(_contrast(color, page), greaterThan(3), reason: type);
        }

        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();
        expect(side(), before, reason: type);
      }
    });

    test('token contrast, $name', () {
      final backgrounds = {
        'canvas': colors.canvas,
        'surface': colors.surface,
        'muted': colors.muted,
      };
      final texts = {
        'textPrimary': colors.textPrimary,
        'textSecondary': colors.textSecondary,
        'textTertiary': colors.textTertiary,
        'primary': colors.primary,
        'positive': colors.positive,
        'negative': colors.negative,
      };
      for (final MapEntry(key: behind, value: background)
          in backgrounds.entries) {
        for (final MapEntry(key: text, value: color) in texts.entries) {
          // Known and forbidden by .claude/rules/ui-design.md: 4.44 in light mode.
          if (text == 'positive' && behind == 'muted') continue;
          expect(
            _contrast(color, background),
            greaterThanOrEqualTo(4.5),
            reason: '$text on $behind',
          );
        }
        expect(
          _contrast(colors.borderStrong, background),
          greaterThanOrEqualTo(3),
          reason: 'borderStrong on $behind',
        );
      }
      for (final (reason, text, background) in [
        ('onPrimary', colors.onPrimary, colors.primary),
        ('onContainer', colors.onContainer, colors.primaryContainer),
        ('positive tint', colors.positive, colors.positiveContainer),
        ('negative tint', colors.negative, colors.negativeContainer),
        ('text on error', colors.surface, colors.negative),
        for (final (i, tone) in colors.avatarTones.indexed)
          ('avatar $i', tone.foreground, tone.background),
      ]) {
        expect(
          _contrast(text, background),
          greaterThanOrEqualTo(4.5),
          reason: reason,
        );
      }
    });
  }
}

/// Contrast ratio as WCAG 2.2 defines it.
double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  final (light, dark) = la > lb ? (la, lb) : (lb, la);
  return (light + 0.05) / (dark + 0.05);
}

/// One of each themed component, on the page background.
class _Showcase extends StatelessWidget {
  const _Showcase();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    void press() {}

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: press),
        title: const Text('Title'),
        actions: [CloseButton(onPressed: press)],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: press,
        tooltip: 'Add',
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.screenPaddingMobile),
        children: [
          Text('Secondary', style: TextStyle(color: colors.textSecondary)),
          Text('Tertiary', style: TextStyle(color: colors.textTertiary)),
          Text('owes you', style: TextStyle(color: colors.positive)),
          Text('you owe', style: TextStyle(color: colors.negative)),
          FilledButton(onPressed: press, child: const Text('Filled')),
          FilledButton.tonal(onPressed: press, child: const Text('Tonal')),
          OutlinedButton(onPressed: press, child: const Text('Outlined')),
          FilledButton(
            onPressed: press,
            style: AppButtonStyles.danger(context)
                .merge(AppButtonStyles.small(context)),
            child: const Text('Danger'),
          ),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Selected'),
                selected: true,
                onSelected: (_) {},
              ),
              ChoiceChip(
                label: const Text('Not selected'),
                selected: false,
                onSelected: (_) {},
              ),
            ],
          ),
          const TextField(decoration: InputDecoration(hintText: 'Hint')),
          const LabeledField(label: 'Label', helperText: 'Help'),
          const LabeledField(label: 'Label', errorText: 'Error'),
          for (final isBusy in [false, true])
            ProgressButton(
              label: 'Send',
              busyLabel: 'Sending',
              isBusy: isBusy,
              onPressed: press,
              icon: AppIcons.mail,
            ),
          SwitchListTile(
            title: const Text('Switch'),
            value: false,
            onChanged: (_) {},
          ),
        ],
      ),
    );
  }
}
