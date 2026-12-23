import 'package:app_ui/app_ui.dart';
import 'package:material_ui/material_ui.dart';

/// The top of the first page of a tab: a large title on the left, also on iPhones.
class TabAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Creates the bar with a translated [title].
  const TabAppBar({required this.title, super.key});

  /// Name of the tab.
  final String title;

  @override
  Size get preferredSize => const Size.fromHeight(AppSizes.appBar);

  @override
  Widget build(BuildContext context) => AppBar(
    centerTitle: false,
    // From AppSpacing.scale. Text starts 4 px further in than the cards below it.
    titleSpacing: 20,
    title: Text(title, style: Theme.of(context).textTheme.headlineSmall),
  );
}
