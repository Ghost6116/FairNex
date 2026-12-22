import 'package:app_ui/app_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Longer than the labels the apps use, so layouts have room to spare.
const germanLabels = ['Gruppen', 'Freunde', 'Aktivitäten', 'Einstellungen'];

/// Shows an [AppScaffold] in a window of [size] logical pixels.
Future<void> showAppScaffold(
  WidgetTester tester,
  Size size, {
  ThemeData? theme,
  List<String> labels = germanLabels,
  int selectedIndex = 0,
  ValueChanged<int>? onSelected,
  Widget panelHeader = const Text('Header'),
  Widget panelFooter = const Text('Footer'),
  Widget body = const SizedBox.expand(),
  TextDirection direction = TextDirection.ltr,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      home: Directionality(
        textDirection: direction,
        child: AppScaffold(
          destinations: [
            for (final label in labels)
              AppDestination(
                icon: Icons.group_outlined,
                selectedIcon: Icons.group,
                label: label,
              ),
          ],
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelected ?? (_) {},
          panelHeader: panelHeader,
          panelFooter: panelFooter,
          body: body,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
