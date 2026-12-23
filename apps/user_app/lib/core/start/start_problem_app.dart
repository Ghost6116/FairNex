import 'package:app_ui/app_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';

/// Shown instead of the app when the device lets it save nothing, for example in a browser that blocks
/// the data of all sites, or when the local database does not open.
///
/// It has no button to try again: Supabase can only be started once per start of the app.
class StartProblemApp extends StatelessWidget {
  const StartProblemApp({this.locale, super.key});

  /// The language that the person has chosen. Null: the language of the device.
  final Locale? locale;

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) {
        final l10n = AppLocalizations.of(context);

        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.formPaddingMobile),
                child: Column(
                  spacing: AppSpacing.listGap,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.startProblemTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Text(l10n.startProblemText, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
