import 'package:admin_web/core/l10n/generated/app_localizations.dart';
import 'package:admin_web/core/router/app_router.dart';
import 'package:app_ui/app_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  usePathUrlStrategy();
  runApp(const FairNexAdminApp());
  // Otherwise screen readers get nothing on the web until someone finds a hidden button.
  SemanticsBinding.instance.ensureSemantics();
}

/// The FairNex admin web app.
class FairNexAdminApp extends StatefulWidget {
  /// Creates the app.
  const FairNexAdminApp({super.key});

  @override
  State<FairNexAdminApp> createState() => _FairNexAdminAppState();
}

class _FairNexAdminAppState extends State<FairNexAdminApp> {
  final GoRouter _router = createAppRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: _router,
  );
}
