import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';
import 'support/show.dart';

const _options = [
  PickerOption(
    value: 'AUD',
    label: 'AUD (AU\$)',
    detail: 'Australischer Dollar',
  ),
  PickerOption(value: 'EUR', label: 'EUR (€)', detail: 'Euro'),
  PickerOption(
    value: 'PLN',
    label: 'PLN (zł)',
    detail: 'Polnischer Złoty',
    searchTerms: ['Zloty polski'],
  ),
  PickerOption(value: 'USD', label: 'USD (\$)', detail: 'US-Dollar'),
];

void main() {
  setUpAll(loadBundledFont);

  final field = find.byType(TextField);
  final list = find.byType(CustomScrollView);

  Future<Future<PickerOption<String>?>> open(
    WidgetTester tester, {
    List<PickerOption<String>> options = _options,
    String? selected = 'EUR',
    bool hasSearch = true,
    Size size = const Size(390, 800),
    double textScale = 1,
  }) async {
    await show(tester, const Text('Below'), size: size, textScale: textScale);
    final result = showPicker(
      tester.element(find.text('Below')),
      title: 'Standardwährung',
      options: options,
      selected: selected,
      search: hasSearch
          ? const PickerSearch(
              label: 'Währung suchen',
              nothingFound: 'Keine Währung passt dazu',
            )
          : null,
    );
    await tester.pumpAndSettle();
    return result;
  }

  List<String> shown(WidgetTester tester) =>
      [
        for (final option in _options)
          if (find.text(option.label).evaluate().isNotEmpty) option.value,
      ]..sort(
        (a, b) => tester
            .getTopLeft(find.textContaining('$a ('))
            .dy
            .compareTo(tester.getTopLeft(find.textContaining('$b (')).dy),
      );

  for (final (kind, size) in [
    ('page', const Size(390, 800)),
    ('dialog', const Size(1000, 800)),
  ]) {
    testWidgets('returns the chosen row, or null, $kind', (tester) async {
      var result = await open(tester, size: size);
      expect(find.byType(Dialog), findsNWidgets(kind == 'dialog' ? 1 : 0));
      await tester.tap(find.text('Polnischer Złoty'));
      await tester.pumpAndSettle();
      expect((await result)?.value, 'PLN');

      result = await open(tester, size: size);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(await result, isNull);
    });
  }

  testWidgets('searches in code, name, sign and further words', (tester) async {
    await open(tester);
    for (final (query, expected) in [
      ('usd', ['USD']),
      ('zloty', ['PLN']),
      ('POLSKI', ['PLN']),
      ('€', ['EUR']),
      ('us', ['USD', 'AUD']),
      ('', ['EUR', 'AUD', 'PLN', 'USD']),
    ]) {
      await tester.enterText(field, query);
      await tester.pumpAndSettle();
      expect(shown(tester), expected, reason: query);
    }
  });

  testWidgets('says that nothing fits, and one tap brings all back', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    expect(find.byIcon(AppIcons.search), findsOneWidget);
    final clear = find.widgetWithIcon(IconButton, AppIcons.close);
    final withoutText = clear.evaluate().length;

    await tester.enterText(field, 'xyz');
    await tester.pumpAndSettle();
    expect(shown(tester), isEmpty);
    expect(
      tester.getSemantics(find.text('Keine Währung passt dazu')),
      isSemantics(label: 'Keine Währung passt dazu', isLiveRegion: true),
    );
    expect(clear, findsNWidgets(withoutText + 1));

    await tester.tap(find.descendant(of: field, matching: clear));
    await tester.pumpAndSettle();
    expect(shown(tester), hasLength(4));
    expect(find.text('Keine Währung passt dazu'), findsNothing);
    handle.dispose();
  });

  testWidgets('the current row has a check mark and is read as chosen', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);

    expect(find.byIcon(AppIcons.check), findsOneWidget);
    expect(
      tester.getCenter(find.byIcon(AppIcons.check)).dy,
      moreOrLessEquals(
        tester.getCenter(find.widgetWithText(TextButton, 'Euro')).dy,
        epsilon: 1,
      ),
    );
    for (final (name, label, isSelected) in [
      ('Euro', 'EUR (€)\nEuro', true),
      ('US-Dollar', 'USD (\$)\nUS-Dollar', false),
    ]) {
      expect(
        tester.getSemantics(find.widgetWithText(TextButton, name)),
        isSemantics(
          label: label,
          isButton: true,
          isSelected: isSelected,
          hasTapAction: true,
        ),
      );
    }
    handle.dispose();
  });

  for (final (kind, size) in [
    ('page', const Size(390, 800)),
    ('dialog', const Size(1000, 800)),
  ]) {
    testWidgets('a long list opens with the current row on top, $kind', (
      tester,
    ) async {
      final rows = [
        for (var i = 0; i < 155; i++)
          PickerOption(value: '$i', label: 'Row $i'),
      ];
      await open(tester, options: rows, selected: '41', size: size);
      expect(find.text('Row 41').hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Row 41')).dy,
        lessThan(tester.getTopLeft(find.text('Row 0')).dy),
      );

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();

      // Without a search the list is short, and its order means something.
      await open(
        tester,
        options: rows.take(3).toList(),
        selected: '2',
        size: size,
        hasSearch: false,
      );
      expect(
        tester.getTopLeft(find.text('Row 2')).dy,
        greaterThan(tester.getTopLeft(find.text('Row 1')).dy),
      );
    });
  }

  for (final (size, keyboard) in [
    (const Size(844, 390), 200.0),
    (const Size(640, 320), 130.0),
    (const Size(568, 320), 170.0),
    (const Size(1000, 600), 300.0),
  ]) {
    testWidgets('a search shows a row above the keyboard at $size', (
      tester,
    ) async {
      await open(
        tester,
        options: [
          for (var i = 0; i < 100; i++)
            PickerOption(value: '$i', label: 'Row $i'),
        ],
        selected: null,
        size: size,
      );
      await tester.tap(field);
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Title and field do not lie on top of each other.
      final title = find.text('Standardwährung');
      final label = find.text('Währung suchen');
      if (title.hitTestable().evaluate().isNotEmpty &&
          label.hitTestable().evaluate().isNotEmpty) {
        expect(tester.getRect(title).overlaps(tester.getRect(label)), isFalse);
      }

      for (final (query, first) in [('row', 'Row 0'), ('99', 'Row 99')]) {
        await tester.enterText(field, query);
        await tester.pumpAndSettle();
        expect(field.hitTestable(), findsOneWidget, reason: query);
        expect(label.hitTestable(), findsOneWidget, reason: query);
        expect(find.text(first).hitTestable(), findsOneWidget, reason: query);
        expect(
          tester.getRect(find.text(first)).bottom,
          lessThanOrEqualTo(size.height - keyboard),
          reason: query,
        );
      }
    });
  }

  testWidgets('works with the keyboard only', (tester) async {
    final result = await open(tester);
    // Close, search field, the current row, the next one.
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect((await result)?.value, 'AUD');
  });

  testWidgets('a search shows its best rows, also in the middle of the list', (
    tester,
  ) async {
    await open(
      tester,
      options: [
        for (var i = 0; i < 100; i++)
          PickerOption(value: '$i', label: 'Row $i'),
      ],
      selected: null,
    );
    await tester.drag(list, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Row 0'), findsNothing);
    // Scrolling up a little brings the field back.
    await tester.drag(list, const Offset(0, 150));
    await tester.pumpAndSettle();
    expect(field.hitTestable(), findsOneWidget);
    expect(find.text('Row 0'), findsNothing);

    await tester.enterText(field, 'row');
    await tester.pumpAndSettle();
    expect(find.text('Row 0').hitTestable(), findsOneWidget);
  });

  testWidgets('a short list needs no search', (tester) async {
    await open(tester, hasSearch: false);

    expect(field, findsNothing);
    expect(shown(tester), hasLength(4));
  });

  testWidgets('a dialog keeps its height while the list gets shorter', (
    tester,
  ) async {
    await open(tester, size: const Size(1000, 800));
    final dialog = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Material),
    );
    final before = tester.getRect(dialog.first);
    expect(before.size, const Size(560, 640));

    await tester.enterText(field, 'xyz');
    await tester.pumpAndSettle();
    expect(tester.getRect(dialog.first), before);
  });

  for (final width in [320.0, 700.0]) {
    testWidgets('fits at $width px with 200% text', (tester) async {
      await open(tester, size: Size(width, 600), textScale: 2);
      expect(tester.takeException(), isNull);

      await tester.enterText(field, 'polnisch');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Polnischer Złoty'));
      expect(tester.takeException(), isNull);
    });
  }
}
