import 'package:app_ui/app_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_routes.dart';

/// The main navigation around the four home tabs.
class HomeShell extends StatelessWidget {
  const HomeShell({required this.shell, super.key});

  /// The open tab. Each tab keeps its own history.
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    // The back button of Android goes to the first tab before it leaves the app.
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: AppScaffold(
        // In the order of AppRoutes.tabs.
        destinations: [
          AppDestination(
            icon: Icons.groups_outlined,
            selectedIcon: Icons.groups,
            label: l10n.tabGroups,
          ),
          AppDestination(
            icon: Icons.person_outline,
            selectedIcon: Icons.person,
            label: l10n.tabFriends,
          ),
          AppDestination(
            icon: Icons.notifications_outlined,
            selectedIcon: Icons.notifications,
            label: l10n.tabActivity,
          ),
          AppDestination(
            icon: Icons.account_circle_outlined,
            selectedIcon: Icons.account_circle,
            label: l10n.tabAccount,
          ),
        ],
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (index) => _select(context, index),
        panelHeader: Text(
          l10n.appTitle,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        body: shell,
      ),
    );
  }

  /// Opens a tab. Choosing the open tab again goes back to its first page.
  void _select(BuildContext context, int index) {
    final isOpen = index == shell.currentIndex;
    // Already there: going again would only add a step to the browser's history.
    if (isOpen && '${GoRouterState.of(context).uri}' == AppRoutes.tabs[index]) {
      return;
    }
    shell.goBranch(index, initialLocation: isOpen);
  }
}
