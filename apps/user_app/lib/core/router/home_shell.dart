import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/presentation/sync_status_view.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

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
          AppDestination(icon: AppIcons.groups, label: l10n.tabGroups),
          AppDestination(icon: AppIcons.friends, label: l10n.tabFriends),
          AppDestination(icon: AppIcons.activity, label: l10n.tabActivity),
          AppDestination(icon: AppIcons.account, label: l10n.tabAccount),
        ],
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (index) => _select(context, index),
        // On phones, pages below a tab have the whole window (M04, M07). A form that lies over the
        // navigation is not one of these pages, so the bar stays below it.
        hasBottomBar: shell.shellRouteContext.match.matches.length == 1,
        panelHeader: FairNexBrand(name: l10n.appTitle),
        panelStatus: const SyncStatusLine(),
        panelPerson: _Person(
          onTap: () =>
              _select(context, AppRoutes.tabs.indexOf(AppRoutes.account)),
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

/// Who is signed in, at the lower end of the side panel (W03).
class _Person extends ConsumerWidget {
  const _Person({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);

    return PersonCard(
      id: profile?.id ?? '',
      name: profile?.displayName ?? '',
      detail: ref.watch(currentEmailProvider),
      onTap: onTap,
    );
  }
}
