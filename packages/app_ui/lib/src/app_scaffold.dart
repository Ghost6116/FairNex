import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:app_ui/src/tokens/app_typography.dart';
import 'package:material_ui/material_ui.dart';

/// One entry of the main navigation.
@immutable
class AppDestination {
  /// Creates a destination.
  const AppDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  /// Icon while another destination is open.
  final IconData icon;

  /// Icon while this destination is open.
  final IconData selectedIcon;

  /// Translated name.
  final String label;
}

/// The app shell. The navigation follows the window width: a bottom bar on phones, a rail from
/// [AppBreakpoints.medium] and a side panel from [AppBreakpoints.expanded].
class AppScaffold extends StatelessWidget {
  /// Creates the shell around [body].
  const AppScaffold({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
    this.panelHeader,
    this.panelFooter,
    super.key,
  });

  /// The main destinations, two or more.
  final List<AppDestination> destinations;

  /// Index of the open destination.
  final int selectedIndex;

  /// Called with the index of the destination the user picks.
  final ValueChanged<int> onDestinationSelected;

  /// The open page.
  final Widget body;

  /// Shown at the top of the side panel, for example the brand. The panel adds the space around it.
  final Widget? panelHeader;

  /// Shown at the bottom of the side panel. The panel adds the space around it.
  final Widget? panelFooter;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final usePanel = width >= AppBreakpoints.expanded;
    final useRail = !usePanel && width >= AppBreakpoints.medium;
    final useBar = !usePanel && !useRail;
    final isLeftToRight = Directionality.of(context) == TextDirection.ltr;

    return Scaffold(
      body: Row(
        children: [
          if (usePanel)
            // The groups make the Tab key go through the navigation first, then the page.
            FocusTraversalGroup(
              child: _SidePanel(
                destinations: destinations,
                selectedIndex: selectedIndex,
                onDestinationSelected: onDestinationSelected,
                header: panelHeader,
                footer: panelFooter,
              ),
            ),
          if (useRail)
            FocusTraversalGroup(
              child: NavigationRail(
                scrollable: true,
                selectedIndex: selectedIndex,
                onDestinationSelected: onDestinationSelected,
                destinations: [
                  for (final destination in destinations)
                    NavigationRailDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.selectedIcon),
                      label: Text(destination.label),
                    ),
                ],
              ),
            ),
          if (!useBar) const VerticalDivider(width: 1),
          // The key keeps the page and its state when the navigation next to it changes.
          Expanded(
            key: const ValueKey('body'),
            child: MediaQuery.removePadding(
              context: context,
              // The rail and the panel already keep clear of the notch on their side.
              removeLeft: !useBar && isLeftToRight,
              removeRight: !useBar && !isLeftToRight,
              child: body,
            ),
          ),
        ],
      ),
      bottomNavigationBar: useBar
          ? DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.of(context).borderSubtle),
                ),
              ),
              child: NavigationBar(
                selectedIndex: selectedIndex,
                onDestinationSelected: onDestinationSelected,
                destinations: [
                  for (final destination in destinations)
                    NavigationDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.selectedIcon),
                      label: destination.label,
                    ),
                ],
              ),
            )
          : null,
    );
  }
}

/// Exactly [AppSizes.sideNav] wide with whole-row highlights, which an extended [NavigationRail]
/// cannot do.
class _SidePanel extends StatelessWidget {
  const _SidePanel({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.header,
    required this.footer,
  });

  final List<AppDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget? header;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isLeftToRight = Directionality.of(context) == TextDirection.ltr;

    return Material(
      color: colors.surface,
      child: SafeArea(
        left: isLeftToRight,
        right: !isLeftToRight,
        child: SizedBox(
          width: AppSizes.sideNav,
          // Scrolls as a whole, so everything can be reached in a low window or with large text.
          child: CustomScrollView(
            primary: false,
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (header case final header?)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                        child: header,
                      ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        spacing: 4,
                        children: [
                          for (var i = 0; i < destinations.length; i++)
                            _row(colors, i),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (footer case final footer?)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(padding: const EdgeInsets.all(24), child: footer),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(AppColors colors, int index) {
    final destination = destinations[index];
    final selected = index == selectedIndex;

    // Its own Material, so the highlight is cut off where the list ends.
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        leading: Icon(selected ? destination.selectedIcon : destination.icon),
        title: Text(destination.label),
        selected: selected,
        onTap: () => onDestinationSelected(index),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        horizontalTitleGap: 12,
        minTileHeight: 48,
        iconColor: colors.textSecondary,
        textColor: colors.textSecondary,
        selectedColor: colors.onContainer,
        selectedTileColor: colors.primaryContainer,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.sideNavItem)),
        ),
        titleTextStyle: AppTypography.bodyStrong,
      ),
    );
  }
}
