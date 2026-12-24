import 'package:app_ui/app_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';
import 'support/show.dart';

void main() {
  setUpAll(loadBundledFont);

  final box = find.byType(InputDecorator);
  final drawnBox = find.descendant(
    of: box,
    matching: find.byWidgetPredicate(
      (widget) => '${widget.runtimeType}' == '_BorderContainer',
    ),
  );

  SelectField field({
    String? value = 'EUR · Euro (€)',
    VoidCallback? onPressed,
    String? hintText,
    String? helperText,
    String? errorText,
    int errorCount = 0,
  }) => SelectField(
    label: 'Standardwährung',
    value: value,
    onPressed: onPressed ?? () {},
    hintText: hintText,
    helperText: helperText,
    errorText: errorText,
    errorCount: errorCount,
  );

  testWidgets('is as large as a LabeledField, with an arrow', (tester) async {
    await show(tester, field(helperText: 'Hilfe'));
    final select = [
      find.text('Standardwährung'),
      box,
      find.text('EUR · Euro (€)'),
      find.text('Hilfe'),
    ].map(tester.getRect).toList();
    final arrow = tester.getRect(find.byIcon(AppIcons.chevronDown));
    expect(select[1].height, AppSizes.fieldBox);
    expect(select[1].right - arrow.right, 16);

    final text = TextEditingController(text: 'EUR · Euro (€)');
    addTearDown(text.dispose);
    await show(
      tester,
      LabeledField(
        label: 'Standardwährung',
        controller: text,
        helperText: 'Hilfe',
      ),
    );
    expect(tester.getRect(find.text('Standardwährung')), select[0]);
    expect(tester.getRect(find.byType(TextField)), select[1]);
    expect(tester.getRect(find.byType(EditableText)).left, select[2].left);
    expect(tester.getRect(find.text('Hilfe')), select[3]);
  });

  testWidgets('a long hint takes no room behind a value', (tester) async {
    Future<double> height({String? hintText}) async {
      await show(
        tester,
        field(value: 'EUR', hintText: hintText),
        size: const Size(320, 800),
        textScale: 2,
      );
      return tester.getSize(box).height;
    }

    expect(
      await height(hintText: 'Wähle eine Währung aus der Liste'),
      await height(),
    );
  });

  testWidgets('a tap, Enter and Space open the list', (tester) async {
    var opened = 0;
    await show(tester, field(onPressed: () => opened++));

    await tester.tap(box);
    expect(opened, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(opened, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(opened, 3);
  });

  testWidgets('screen readers hear one button with the value', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, field(helperText: 'Hilfe'));
    expect(
      tester.getSemantics(find.byType(InkWell)),
      isSemantics(
        label: 'Standardwährung',
        value: 'EUR · Euro (€)',
        hint: 'Hilfe',
        isButton: true,
        isFocusable: true,
        hasTapAction: true,
        validationResult: SemanticsValidationResult.none,
      ),
    );
    expect(find.semantics.byLabel('Standardwährung'), findsOne);

    await show(
      tester,
      field(value: null, hintText: 'Wähle eine', errorText: 'Fehler'),
    );
    expect(
      tester.getSemantics(find.byType(InkWell)),
      isSemantics(
        label: 'Standardwährung',
        value: 'Wähle eine',
        hint: 'Fehler',
        isButton: true,
        validationResult: SemanticsValidationResult.invalid,
      ),
    );
    expect(
      tester.getSemantics(find.text('Fehler')),
      isSemantics(label: 'Fehler', isLiveRegion: true),
    );
    handle.dispose();
  });

  for (final (name, theme, colors) in [
    ('light', AppTheme.light, AppColors.light),
    ('dark', AppTheme.dark, AppColors.dark),
  ]) {
    testWidgets('the outline shows focus and error, $name', (tester) async {
      PaintPattern outline(Color color) => paints
        ..rrect(color: colors.muted)
        ..rrect(color: color);

      await show(tester, field(), theme: theme);
      expect(drawnBox, outline(colors.borderStrong));

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(drawnBox, outline(colors.primary));

      FocusManager.instance.primaryFocus!.unfocus();
      await show(
        tester,
        field(helperText: 'Hilfe', errorText: 'Fehler'),
        theme: theme,
      );
      expect(drawnBox, outline(colors.negative));
      expect(find.text('Hilfe'), findsNothing);
      expect(
        tester.widget<Text>(find.text('Fehler')).style!.color,
        colors.negative,
      );
    });
  }

  testWidgets('a new error brings the field into view and gives it the focus', (
    tester,
  ) async {
    Widget form(int errorCount) => Column(
      children: [
        field(
          errorText: errorCount == 0 ? null : 'Fehler',
          errorCount: errorCount,
        ),
        const SizedBox(height: 2000),
      ],
    );
    await show(tester, form(0));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    scroll.position.jumpTo(1500);
    await tester.pump();

    await show(tester, form(1));
    expect(scroll.position.pixels, lessThan(100));
    expect(Focus.of(tester.element(box)).hasPrimaryFocus, isTrue);
  });

  testWidgets('long German texts fit at 320 px and 200%', (tester) async {
    await show(
      tester,
      Column(
        children: [
          field(
            value: 'BAM · Bosnien-Herzegowina, konvertierbare Mark (KM)',
            errorText:
                'Diese Währung kennt der Server noch nicht. Wähle eine andere.',
          ),
          const ReadOnlyField(
            label: 'E-Mail-Adresse',
            value: 'maximiliane.von.hohenstein@verwaltung.example.com',
            helperText: 'Mit dieser Adresse meldest du dich an.',
          ),
        ],
      ),
      size: const Size(320, 1200),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    for (final part in ['BAM', 'maximiliane']) {
      final text = tester.getRect(find.textContaining(part));
      final around = tester.getRect(
        find.ancestor(of: find.textContaining(part), matching: box),
      );
      expect(
        text.height,
        greaterThan(24 * 2 * 1.5),
        reason: 'more than a line',
      );
      expect(around.contains(text.topLeft), isTrue);
      expect(around.contains(text.bottomRight), isTrue);
    }
  });

  testWidgets('a ReadOnlyField is only text', (tester) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      const ReadOnlyField(
        label: 'E-Mail',
        value: 'lena@example.com',
        helperText: 'Hilfe',
      ),
    );

    expect(tester.getSize(box).height, AppSizes.fieldBox);
    expect(
      tester.getSemantics(box),
      isSemantics(
        label: 'E-Mail',
        value: 'lena@example.com',
        isButton: false,
        isTextField: false,
        isFocusable: false,
        hasTapAction: false,
      ),
    );
    expect(find.semantics.byLabel('E-Mail'), findsOne);
    handle.dispose();
  });
}
