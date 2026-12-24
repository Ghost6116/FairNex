import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/leftover_data.dart';
import 'package:user_app/features/auth/domain/sign_out.dart';

/// What did not work in the last sign-out, one card for each problem. Each one goes away when it is no
/// longer true.
List<Widget> signOutNotices(WidgetRef ref, AppLocalizations l10n) {
  final leftover = ref.watch(currentLeftoverProvider);
  final doOthersStay = ref.watch(signOutProvider) is SignOutOthersStay;
  // Somebody who is only signing in again has not signed out.
  if (ref.watch(currentAccountProvider) is SignedIn) return const [];

  return [
    if (leftover == LeftoverData.inUse)
      _Notice(title: l10n.dataInUseTitle, text: l10n.dataInUseText),
    if (leftover == LeftoverData.notDeleted)
      _Notice(title: l10n.dataNotDeletedTitle, text: l10n.dataNotDeletedText),
    if (doOthersStay)
      _Notice(title: l10n.othersSignedInTitle, text: l10n.othersSignedInText),
  ];
}

class _Notice extends StatelessWidget {
  const _Notice({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: StatusCard(
      icon: AppIcons.warning,
      title: title,
      text: text,
      tone: StatusTone.negative,
    ),
  );
}
