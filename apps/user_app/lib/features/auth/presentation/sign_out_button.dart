import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/features/auth/domain/sign_out.dart';

/// Signs this device out without a question. Only for pages on which there is nothing to lose, or that say
/// before what is lost.
class SignOutButton extends ConsumerWidget {
  const SignOutButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(signOutProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        OutlinedButton(
          onPressed: state.isBusy
              ? null
              : () => ref.read(signOutProvider.notifier).signOutAtOnce(),
          child: Text(l10n.signOut),
        ),
        if (state is SignOutFailed)
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              l10n.signOutFailed,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.of(context).negative),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }
}
