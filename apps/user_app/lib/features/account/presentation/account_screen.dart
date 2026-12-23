import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/tab_app_bar.dart';

/// Placeholder for the Account tab.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: TabAppBar(title: AppLocalizations.of(context).tabAccount),
  );
}
