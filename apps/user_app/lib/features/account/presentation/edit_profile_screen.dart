import 'package:app_ui/app_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/features/account/presentation/profile_form.dart';

/// The form for the own profile, for somebody who has one already. A [PageOrDialog] shows it.
class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => ProfileForm(
    savesWithEnter: true,
    onSaved: () => Navigator.pop(context),
    frame: (context, form) {
      final l10n = AppLocalizations.of(context);

      return PageOrDialogFrame(
        title: l10n.editProfile,
        mainButton: ProgressButton(
          label: l10n.save,
          busyLabel: l10n.saving,
          isBusy: form.isSaving,
          onPressed: form.save,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.listGap,
          children: [
            Center(child: form.avatar(AppSizes.avatarProfileLarge)),
            ...form.fields,
            ?form.problem,
          ],
        ),
      );
    },
  );
}
