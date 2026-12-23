import 'package:admin_web/core/l10n/generated/app_localizations.dart';
import 'package:admin_web/core/router/app_routes.dart';
import 'package:app_ui/app_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shown when an address leads nowhere.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.formPaddingMobile),
            child: Column(
              spacing: AppSpacing.sectionGap,
              children: [
                // Without an app bar, the title has to say itself that it is one.
                Semantics(
                  header: true,
                  namesRoute: true,
                  child: Text(
                    l10n.pageNotFound,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                ),
                FilledButton(
                  onPressed: () => context.go(AppRoutes.signIn),
                  child: Text(l10n.goToSignIn),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
