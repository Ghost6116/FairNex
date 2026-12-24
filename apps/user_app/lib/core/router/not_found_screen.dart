import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/core/router/message_page.dart';

/// Shown when an address leads nowhere.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return MessagePage(
      title: l10n.pageNotFound,
      actions: [
        FilledButton(
          onPressed: () => context.go(AppRoutes.groups),
          child: Text(l10n.goToGroups),
        ),
      ],
    );
  }
}
