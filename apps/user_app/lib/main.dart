import 'package:app_ui/app_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_router.dart';

void main() {
  usePathUrlStrategy();
  runApp(const ProviderScope(child: FairNexApp()));
  // Otherwise screen readers get nothing on the web until someone finds a hidden button.
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();
}

/// The FairNex user app.
class FairNexApp extends ConsumerWidget {
  /// Creates the app.
  const FairNexApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: ref.watch(appRouterProvider),
  );
}
