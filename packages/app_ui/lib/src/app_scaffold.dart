import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:material_ui/material_ui.dart';

/// One entry of the main navigation.
@immutable
class AppDestination {
  /// Creates a destination.
  const AppDestination({required this.icon, required this.label});

  /// Stands for the destination.
  final IconData icon;

  /// Translated name.
  final String label;
}

/// The app shell. The navigation follows the window width: a bottom bar on phones, a rail from
/// [AppBreakpoints.medium] and a side panel from [AppBreakpoints.expanded].
///
/// The open destination has a small bar and a bolder label, because its colours alone are hard to see.
class AppScaffold extends StatelessWidget {
  /// Creates the shell around [body].
  const AppScaffold({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
    this.hasBottomBar = true,
    this.panelHeader,
    this.panelStatus,
    this.panelPerson,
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

  /// Whether phones show the bottom bar. The rail and the side panel are always there.
  final bool hasBottomBar;

  /// Shown at the top of the side panel, usually a `FairNexBrand`. The panel adds the space around it.
  final Widget? panelHeader;

  /// One line near the bottom of the side panel, usually a `StatusLine`.
  final Widget? panelStatus;

  /// Shown at the bottom of the side panel, usually a `PersonCard`.
  final Widget? panelPerson;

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
                status: panelStatus,
                person: panelPerson,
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
                      icon: _FocusRing(child: Icon(destination.icon)),
                      selectedIcon: _FocusRing(
                        child: _OpenIcon(destination.icon),
                      ),
                      label: Text(destination.label),
                    ),
                ],
              ),
            ),
          if (useRail) const VerticalDivider(width: 1),
          // The key keeps the page and its state when the navigation next to it changes.
          Expanded(
            key: const ValueKey('body'),
            child: MediaQuery.removePadding(
              context: context,
              // The rail and the panel already keep clear of the notch on their side.
              removeLeft: !useBar && isLeftToRight,
              removeRight: !useBar && !isLeftToRight,
              child: FocusTraversalGroup(
                policy: _LeaveEmptyPages(),
                child: body,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: useBar && hasBottomBar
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
                      icon: _FocusRing(child: Icon(destination.icon)),
                      selectedIcon: _FocusRing(
                        child: _OpenIcon(destination.icon),
                      ),
                      label: destination.label,
                    ),
                ],
              ),
            )
          : null,
    );
  }
}

/// The sign of the open destination.
class _OpenBar extends StatelessWidget {
  const _OpenBar({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: AppColors.of(context).primary,
        shape: const StadiumBorder(),
      ),
    ),
  );
}

/// The icon of the open destination, as large as the others, with the bar below it.
class _OpenIcon extends StatelessWidget {
  const _OpenIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.bottomCenter,
    children: [
      // Moved up, so that icon and bar together are in the middle of the highlight.
      Transform.translate(offset: const Offset(0, -3), child: Icon(icon)),
      const _OpenBar(width: 16, height: 3),
    ],
  );
}

/// The line around the destination that has the focus of the keyboard, as around every button.
BorderSide _ring(BuildContext context) => Focus.of(context).hasFocus
    ? BorderSide(color: AppColors.of(context).primary, width: 2)
    : BorderSide.none;

/// The ring in the bar and the rail. Material has none there: it only tints the highlight behind the icon,
/// which is hard to see.
class _FocusRing extends StatelessWidget {
  const _FocusRing({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      // As large as the highlight of the rail. The one of the bar is a little wider.
      Positioned.fill(
        left: -16,
        top: -4,
        right: -16,
        bottom: -4,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.all(
                Radius.circular(AppRadii.bottomNavIndicator),
              ),
              side: _ring(context),
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

/// Lets the Tab key leave a page that has nothing to press, for example while it is loading.
///
/// Flutter keeps the focus inside of such a page, and nobody would get to the navigation with a keyboard.
class _LeaveEmptyPages extends ReadingOrderTraversalPolicy {
  @override
  bool next(FocusNode currentNode) =>
      _around(currentNode)?.nextFocus() ?? super.next(currentNode);

  @override
  bool previous(FocusNode currentNode) =>
      _around(currentNode)?.previousFocus() ?? super.previous(currentNode);

  static FocusScopeNode? _around(FocusNode node) =>
      node is FocusScopeNode && node.traversalDescendants.isEmpty
      ? node.enclosingScope
      : null;
}

/// Exactly [AppSizes.sideNav] wide with whole-row highlights, which an extended [NavigationRail]
/// cannot do.
class _SidePanel extends StatelessWidget {
  const _SidePanel({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.header,
    required this.status,
    required this.person,
  });

  final List<AppDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget? header;
  final Widget? status;
  final Widget? person;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isLeftToRight = Directionality.of(context) == TextDirection.ltr;

    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: BorderDirectional(end: BorderSide(color: colors.borderSubtle)),
      ),
      child: Material(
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
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 10),
                          child: header,
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        // With 48 px, the rows are easy to hit with a finger too. The design has rows of 44 px
                        // with 6 px between them, so they start at the same places.
                        child: Column(
                          spacing: 2,
                          children: [
                            for (var i = 0; i < destinations.length; i++)
                              _row(context, colors, i),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (status != null || person != null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          if (status case final status?)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: status,
                            ),
                          ?person,
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, AppColors colors, int index) {
    final destination = destinations[index];
    final selected = index == selectedIndex;
    final text = Theme.of(context).textTheme;

    // Its own Material, so the highlight is cut off where the list ends.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            child: Builder(
              builder: (context) => ListTile(
                leading: Icon(destination.icon),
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
                shape: RoundedRectangleBorder(
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppRadii.sideNavItem),
                  ),
                  side: _ring(context),
                ),
                titleTextStyle: selected ? text.titleSmall : text.bodyLarge,
              ),
            ),
          ),
          if (selected)
            const Padding(
              padding: EdgeInsetsDirectional.only(start: 2),
              child: _OpenBar(width: 3, height: 20),
            ),
        ],
      ),
    );
  }
}
