import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/presentation/email_screen.dart';
import 'package:user_app/features/auth/presentation/example_card.dart';
import 'package:user_app/features/auth/presentation/language_switch.dart';
import 'package:user_app/features/auth/presentation/session_ended_notice.dart';
import 'package:user_app/features/auth/presentation/sign_in_step.dart';
import 'package:user_app/features/auth/presentation/sign_out_notices.dart';
import 'package:user_app/features/auth/presentation/welcome_shell.dart';

/// The first page for somebody who is not signed in (M01). In wide windows it is the first step of the
/// sign-in right away (W01).
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Without the focus in the field: the person has not decided to type anything yet.
    if (hasWelcomePanel(context)) return const EmailScreen(autofocus: false);

    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final hasEnded =
        ref.watch(currentAccountProvider) ==
        const SignedOut(endedByServer: true);
    final notices = [
      if (hasEnded) const SessionEndedNotice(),
      ...signOutNotices(ref, l10n),
    ];

    return Scaffold(
      body: FormFrame(
        footer: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            FilledButton.icon(
              onPressed: () => context.goToStep(AppRoutes.welcomeEmail),
              // The same on both sides, or the words are not in the middle.
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 24),
              ),
              icon: const Icon(AppIcons.mail),
              label: Text(l10n.continueWithEmail),
            ),
            const LanguageSwitch(),
          ],
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const FairNexLogo(size: 76),
              const SizedBox(height: 14),
              Semantics(
                container: true,
                header: true,
                namesRoute: true,
                child: Text(l10n.appTitle, style: text.headlineLarge),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.welcomeTagline,
                style: text.bodyLarge?.copyWith(
                  color: AppColors.of(context).textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              // Measured in M01. The spacing scale has no such step.
              const SizedBox(height: 36),
              if (notices.isEmpty)
                const ExampleCard(rows: 2)
              else
                Column(spacing: AppSpacing.listGap, children: notices),
            ],
          ),
        ),
      ),
    );
  }
}
