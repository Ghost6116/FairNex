import 'package:app_ui/app_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Checks the drawn size of every themed component on the current platform.
///
/// A theme is built once per test file, so Android and Windows need a file each.
void testComponentSizes() {
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Center(child: child)),
    ),
  );

  // The drawn button. The widget itself also contains the invisible part of the tap target.
  Size drawn(WidgetTester tester, Type button) => tester.getSize(
    find.descendant(of: find.byType(button), matching: find.byType(Material)),
  );

  const text = Text('Aa');
  void press() {}
  for (final (name, type, build)
      in <(String, Type, Widget Function(ButtonStyle?))>[
        (
          'filled',
          FilledButton,
          (style) => FilledButton(onPressed: press, style: style, child: text),
        ),
        (
          'tonal',
          FilledButton,
          (style) =>
              FilledButton.tonal(onPressed: press, style: style, child: text),
        ),
        (
          'outlined',
          OutlinedButton,
          (style) =>
              OutlinedButton(onPressed: press, style: style, child: text),
        ),
      ]) {
    testWidgets('$name button is 48 high, the small one 36', (tester) async {
      await show(tester, Builder(builder: (_) => build(null)));
      expect(drawn(tester, type).height, AppSizes.buttonLarge);

      // The same button changes size, so this also covers the animation between the two.
      await show(
        tester,
        Builder(builder: (context) => build(AppButtonStyles.small(context))),
      );
      await tester.pumpAndSettle();
      expect(drawn(tester, type).height, AppSizes.buttonSmall);
      expect(
        tester.getSize(find.byType(type)).height,
        greaterThanOrEqualTo(kMinInteractiveDimension),
        reason: 'the tap target stays large',
      );
    });
  }

  testWidgets('icon button is 40 wide and high', (tester) async {
    await show(
      tester,
      IconButton.filledTonal(onPressed: () {}, icon: const Icon(Icons.add)),
    );
    expect(drawn(tester, IconButton), const Size.square(AppSizes.iconButton));
  });

  testWidgets('chip is 36 high', (tester) async {
    await show(
      tester,
      ChoiceChip(label: const Text('Aa'), selected: true, onSelected: (_) {}),
    );
    expect(drawn(tester, ChoiceChip).height, AppSizes.chip);
  });

  testWidgets('text field is 52 high', (tester) async {
    await show(tester, const TextField());
    expect(tester.getSize(find.byType(TextField)).height, AppSizes.fieldBox);
  });

  testWidgets('floating action button is 60 wide and high', (tester) async {
    await show(
      tester,
      FloatingActionButton(onPressed: () {}, child: const Icon(Icons.add)),
    );
    expect(
      tester.getSize(find.byType(FloatingActionButton)),
      const Size.square(AppSizes.fab),
    );
  });

  testWidgets('app bar is 56 high', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(appBar: AppBar(title: const Text('Aa'))),
      ),
    );
    expect(tester.getSize(find.byType(AppBar)).height, AppSizes.appBar);
  });
}
