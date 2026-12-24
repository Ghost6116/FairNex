import 'package:app_ui/app_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/message_page.dart';
import 'package:user_app/features/auth/presentation/sign_out_button.dart';

/// Shown instead of the app when the device lets it save nothing, for example in a browser that blocks
/// the data of all sites, or when the local database does not open.
///
/// It has no button to try again: Supabase can only be started once per start of the app.
class StartProblemApp extends StatelessWidget {
  const StartProblemApp({this.locale, this.canSignOut = false, super.key});

  /// The language that the person has chosen. Null: the language of the device.
  final Locale? locale;

  /// Whether somebody is signed in and only their database does not open. Without a sign-out, nobody would
  /// ever get out of a damaged one.
  final bool canSignOut;

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    // Not as `home`: this app has no page for the address that the browser or a link has opened.
    builder: (context, _) {
      final l10n = AppLocalizations.of(context);

      return MessagePage(
        title: l10n.startProblemTitle,
        text: [
          l10n.startProblemText,
          if (canSignOut) l10n.startProblemSignOut,
        ].join('\n\n'),
        actions: [if (canSignOut) const SignOutButton()],
      );
    },
  );
}
