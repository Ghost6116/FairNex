import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/features/account/presentation/profile_form.dart';
import 'package:user_app/features/auth/presentation/sign_out_dialog.dart';
import 'package:user_app/features/auth/presentation/welcome_shell.dart';

/// Asks somebody who is new for a name and a currency: on a page of its own (M02), in wide windows in a card
/// (W02). The route guard leads on as soon as both are saved.
class ProfileSetupScreen extends StatelessWidget {
  const ProfileSetupScreen({super.key});

  @override
  Widget build(BuildContext context) => ProfileForm(
    // Wide from the same width as the steps of the sign-in before it.
    frame: (context, form) =>
        hasWelcomePanel(context) ? _Card(form: form) : _Page(form: form),
  );
}

class _Page extends StatelessWidget {
  const _Page({required this.form});

  final ProfileFormParts form;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      // The sign-in before this page is over, so there is nothing to go back to.
      actions: const [_SignOut()],
      // The words end where the fields end.
      actionsPadding: const EdgeInsetsDirectional.only(end: 12),
    ),
    body: FormFrame(
      footer: _ContinueButton(form: form),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.listGap,
        children: [
          const _Title(),
          Center(child: form.avatar(AppSizes.avatarProfileLarge)),
          ...form.fields,
          ?form.problem,
        ],
      ),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.form});

  final ProfileFormParts form;

  // Measured in W02.
  static const double _width = 680;
  static const double _avatar = 80;
  static const double _gap = 20;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.formPaddingMobile),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _width),
          child: Card(
            // Otherwise screen readers read the whole card as one long sentence.
            semanticContainer: false,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.authCard),
              side: BorderSide(color: AppColors.of(context).borderSubtle),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _gap,
                children: [
                  Row(
                    spacing: 16,
                    children: [
                      Expanded(
                        child: FairNexBrand(
                          name: AppLocalizations.of(context).appTitle,
                        ),
                      ),
                      const _SignOut(),
                    ],
                  ),
                  const _Title(),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: form.avatar(_avatar),
                  ),
                  if (hasLargeText(context))
                    ...form.fields
                  else
                    // Two fields next to each other.
                    for (var i = 0; i < form.fields.length; i += 2)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 16,
                        children: [
                          for (final field in form.fields.skip(i).take(2))
                            Expanded(
                              // Otherwise screen readers read both names first, and an error after the
                              // field next to it.
                              child: Semantics(
                                container: true,
                                explicitChildNodes: true,
                                child: field,
                              ),
                            ),
                        ],
                      ),
                  ?form.problem,
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _ContinueButton(form: form, icon: AppIcons.forward),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.listGap,
      children: [
        Semantics(
          container: true,
          header: true,
          namesRoute: true,
          child: Text(l10n.profileSetupTitle, style: text.headlineSmall),
        ),
        Text(
          l10n.profileSetupText,
          style: text.bodyLarge?.copyWith(
            color: AppColors.of(context).textSecondary,
          ),
        ),
      ],
    );
  }
}

class _SignOut extends ConsumerWidget {
  const _SignOut();

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    onPressed: () => showSignOutDialog(context, ref),
    child: Text(AppLocalizations.of(context).signOut),
  );
}

class _ContinueButton extends StatelessWidget {
  const _ContinueButton({required this.form, this.icon});

  final ProfileFormParts form;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return ProgressButton(
      label: l10n.continueButton,
      busyLabel: l10n.saving,
      isBusy: form.isSaving,
      onPressed: form.save,
      icon: icon,
    );
  }
}
