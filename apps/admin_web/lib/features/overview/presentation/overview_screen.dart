import 'package:admin_web/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Placeholder for the dashboard. Empty until phase 4.
class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).overviewTitle)),
  );
}
