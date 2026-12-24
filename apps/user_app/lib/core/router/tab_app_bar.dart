import 'package:app_ui/app_ui.dart';
import 'package:material_ui/material_ui.dart';

/// The top of the first page of a tab: a large title on the left, also on iPhones. Next to the side panel it is
/// higher and starts further in, like the pages in W03.
class TabAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Creates the bar with a translated [title].
  const TabAppBar({required this.title, super.key});

  /// Name of the tab.
  final String title;

  static const double _wideHeight = 84;

  /// The most it needs. The page starts below what [build] uses of it.
  @override
  Size get preferredSize => const Size.fromHeight(_wideHeight);

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;
    final height = isWide ? _wideHeight : AppSizes.appBar;

    return SizedBox(
      height: MediaQuery.paddingOf(context).top + height,
      child: AppBar(
        centerTitle: false,
        toolbarHeight: height,
        // On phones, text starts 4 px further in than the cards below it.
        titleSpacing: isWide ? AppSpacing.contentPaddingWeb : 20,
        title: Text(title, style: Theme.of(context).textTheme.headlineSmall),
      ),
    );
  }
}
