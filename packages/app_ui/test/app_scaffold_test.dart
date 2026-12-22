import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';
import 'support/show_app_scaffold.dart';

void main() {
  setUpAll(loadBundledFont);

  final bar = find.byType(NavigationBar);
  final rail = find.byType(NavigationRail);
  final panelRows = find.byType(ListTile);

  for (final (width, hasBar, hasRail, hasPanel) in [
    (599.0, true, false, false),
    (600.0, false, true, false),
    (1199.0, false, true, false),
    (1200.0, false, false, true),
  ]) {
    testWidgets('$width px shows the right navigation', (tester) async {
      await showAppScaffold(tester, Size(width, 800));

      expect(bar, hasBar ? findsOneWidget : findsNothing);
      expect(rail, hasRail ? findsOneWidget : findsNothing);
      expect(panelRows, hasPanel ? findsNWidgets(4) : findsNothing);
      for (final slot in ['Header', 'Footer']) {
        expect(find.text(slot), hasPanel ? findsOneWidget : findsNothing);
      }
      if (hasPanel) {
        double y(Finder finder) => tester.getCenter(finder).dy;
        expect(y(find.text('Header')), lessThan(y(panelRows.first)));
        expect(y(find.text('Footer')), greaterThan(y(panelRows.last)));
      }
    });
  }

  for (final width in [390.0, 800.0, 1440.0]) {
    testWidgets('marks the open destination at $width px', (tester) async {
      final handle = tester.ensureSemantics();
      await showAppScaffold(tester, Size(width, 800), selectedIndex: 2);

      for (final (index, label) in germanLabels.indexed) {
        expect(
          tester.getSemantics(find.text(label)),
          isSemantics(isSelected: index == 2),
          reason: label,
        );
      }
      expect(find.byIcon(Icons.group), findsOneWidget);
      expect(find.byIcon(Icons.group_outlined), findsNWidgets(3));
      handle.dispose();
    });
  }

  for (final width in [800.0, 1440.0]) {
    testWidgets('Tab goes down the navigation, then to the page, $width px', (
      tester,
    ) async {
      // Labels of different widths, because the default order also looks at the left edges.
      const labels = ['Konto', 'Einstellungen', 'Ort', 'Aktivitäten'];
      const page = ['Page 1', 'Page 2'];
      await showAppScaffold(
        tester,
        Size(width, 800),
        labels: labels,
        body: Column(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final text in page)
              TextButton(onPressed: () {}, child: Text(text)),
          ],
        ),
      );

      final visited = <String>[];
      for (var i = 0; i < labels.length + page.length; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus!.rect;
        visited.add(
          [...labels, ...page].firstWhere(
            (text) => focused.contains(tester.getCenter(find.text(text))),
          ),
        );
      }

      expect(visited, [...labels, ...page]);
    });
  }

  for (final width in [390.0, 800.0, 1440.0]) {
    testWidgets('reports the picked destination at $width px', (tester) async {
      final picked = <int>[];
      await showAppScaffold(tester, Size(width, 800), onSelected: picked.add);

      for (final label in germanLabels) {
        await tester.tap(find.text(label));
      }

      expect(picked, [0, 1, 2, 3]);
    });
  }

  for (final size in const [
    Size(320, 640),
    Size(390, 844),
    Size(599, 800),
    Size(600, 800),
    Size(740, 320), // a small phone on its side
    Size(1200, 600),
  ]) {
    testWidgets('fits at 200% text on $size', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      // An overflow makes the test fail by itself, except in the bottom bar, which reports none.
      await showAppScaffold(tester, size);

      if (bar.evaluate().isEmpty) return;
      final barArea = tester.getRect(bar);
      for (final label in germanLabels) {
        final area = tester.getRect(find.text(label));
        expect(area.top, greaterThan(barArea.top), reason: label);
        expect(area.bottom, lessThan(barArea.bottom), reason: label);
      }
    });
  }

  testWidgets('the side panel scrolls when the window is low', (tester) async {
    final picked = <int>[];
    await showAppScaffold(
      tester,
      const Size(1200, 360),
      onSelected: picked.add,
      panelHeader: const SizedBox(height: 200, child: Text('Header')),
      panelFooter: const SizedBox(height: 200, child: Text('Footer')),
    );

    await tester.ensureVisible(find.text(germanLabels.last));
    await tester.pumpAndSettle();
    await tester.tap(find.text(germanLabels.last));
    expect(picked, [3]);

    // Each row draws its highlight inside the list, so it is cut off where the list ends.
    expect(
      find.descendant(
        of: find.byType(Scrollable),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Material && widget.type == MaterialType.transparency,
        ),
      ),
      findsNWidgets(germanLabels.length),
    );
  });

  testWidgets('the side panel is 264 px wide, whatever the labels', (
    tester,
  ) async {
    await showAppScaffold(
      tester,
      const Size(1200, 800),
      labels: ['A', 'Benachrichtigungseinstellungen und Datenschutz'],
      body: const Placeholder(),
    );

    const divider = 1;
    expect(
      tester.getTopLeft(find.byType(Placeholder)).dx,
      AppSizes.sideNav + divider,
    );
  });

  testWidgets('the bottom bar is 64 px high plus the safe area', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    await showAppScaffold(tester, const Size(390, 844));

    expect(tester.getSize(bar).height, 64 + 34);
  });

  testWidgets('the page keeps its state when the window is resized', (
    tester,
  ) async {
    await showAppScaffold(tester, const Size(390, 800), body: const _Counter());
    await tester.tap(find.text('0'));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);

    for (final width in [800.0, 1440.0, 390.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget, reason: '$width px');
    }
  });

  for (final (width, direction, left, right) in [
    (800.0, TextDirection.ltr, 0.0, 40.0),
    (800.0, TextDirection.rtl, 40.0, 0.0),
    (1200.0, TextDirection.ltr, 0.0, 40.0),
    (1200.0, TextDirection.rtl, 40.0, 0.0),
  ]) {
    testWidgets('only the navigation avoids the notch, $width $direction', (
      tester,
    ) async {
      tester.view.padding = const FakeViewPadding(left: 40, right: 40);
      tester.view.viewPadding = const FakeViewPadding(left: 40, right: 40);
      late EdgeInsets bodyPadding;
      await showAppScaffold(
        tester,
        Size(width, 390),
        direction: direction,
        body: Builder(
          builder: (context) {
            bodyPadding = MediaQuery.paddingOf(context);
            return const SizedBox.expand();
          },
        ),
      );

      expect(bodyPadding.left, left);
      expect(bodyPadding.right, right);
    });
  }
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => _count++),
    child: Text('$_count'),
  );
}
