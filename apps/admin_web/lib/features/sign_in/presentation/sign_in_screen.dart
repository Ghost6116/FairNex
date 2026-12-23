import 'package:admin_web/core/l10n/generated/app_localizations.dart';
import 'package:app_ui/app_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Placeholder for the sign-in page. Has no form until phase 4 builds sign-in.
class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.contentPaddingWeb),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              // Otherwise screen readers read the whole card as one long sentence.
              semanticContainer: false,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.authCard),
                side: BorderSide(color: colors.borderSubtle),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.contentPaddingWeb),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.listGap,
                  children: [
                    const _Brand(),
                    Semantics(
                      container: true,
                      header: true,
                      namesRoute: true,
                      child: Text(l10n.signInTitle, style: text.headlineSmall),
                    ),
                    Text(
                      l10n.signInNotReady,
                      style: text.bodyLarge?.copyWith(
                        color: colors.textSecondary,
                      ),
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
}

/// The product name with a badge, so nobody takes this for the user app.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;

    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          l10n.brandName,
          style: text.titleLarge?.copyWith(color: colors.primary),
        ),
        DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.primaryContainer,
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              l10n.adminBadge,
              style: text.labelSmall?.copyWith(color: colors.onContainer),
            ),
          ),
        ),
      ],
    );
  }
}
