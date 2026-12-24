import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/core/router/route_guard.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/presentation/language_switch.dart';
import 'package:user_app/features/auth/presentation/sign_out_notices.dart';
import 'package:user_app/features/auth/presentation/welcome_shell.dart';

/// The page of one step of the sign-in: full screen on phones and tablets, a card next to the panel in
/// wide windows.
class SignInStep extends ConsumerWidget {
  const SignInStep({
    required this.title,
    required this.children,
    required this.button,
    this.links = const [],
    super.key,
  });

  /// Name of the page.
  final String title;

  /// Texts and the field.
  final List<Widget> children;

  /// The main button.
  final Widget button;

  /// What else the person can do, below the field or the button.
  final List<Widget> links;

  // Measured in W01.
  static const double _cardWidth = 460;
  static const double _cardPadding = 40;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final heading = Semantics(
      container: true,
      header: true,
      namesRoute: true,
      child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
    );

    if (!hasWelcomePanel(context)) {
      return Scaffold(
        appBar: AppBar(),
        body: FormFrame(
          footer: button,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.listGap,
            children: [heading, ...children, ...links],
          ),
        ),
      );
    }

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.formPaddingMobile),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _cardWidth),
            child: Column(
              spacing: 10,
              children: [
                // On smaller screens the welcome page has them. Here that one is a step too.
                ...signOutNotices(ref, AppLocalizations.of(context)),
                Card(
                  // Otherwise screen readers read the whole card as one long sentence.
                  semanticContainer: false,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.authCard),
                    side: BorderSide(color: AppColors.of(context).borderSubtle),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(_cardPadding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.listGap,
                      children: [
                        heading,
                        ...children,
                        button,
                        ...links,
                        // Smaller windows have an arrow back. For somebody who is signed in, the guard turns
                        // this into the page that they come from.
                        if (ref.watch(currentAccountProvider) is SignedIn)
                          TextButton(
                            onPressed: () =>
                                context.goToStep(AppRoutes.welcome),
                            child: Text(
                              AppLocalizations.of(context).notNow,
                              textAlign: TextAlign.center,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const LanguageSwitch(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Moves between the steps of the sign-in.
extension SignInSteps on BuildContext {
  /// Opens the step at [path] and keeps the page that the person wanted (see `redirectFor`).
  void goToStep(String path) {
    // Not with GoRouterState.of: on a page that is just closing, it never returns.
    final router = GoRouter.of(this);
    router.go('${router.state.uri.replace(path: path)}');
  }

  /// Opens the sign-in for somebody who has to sign in again. It leads back to the open page.
  void signInAgain() {
    final router = GoRouter.of(this);
    router.go(onTheWayTo(AppRoutes.welcomeEmail, router.state.uri));
  }
}
