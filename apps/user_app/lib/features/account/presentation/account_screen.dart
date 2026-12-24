import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/config/app_version.dart';
import 'package:user_app/core/l10n/app_language.dart';
import 'package:user_app/core/l10n/currencies.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/core/router/tab_app_bar.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/presentation/choices.dart';
import 'package:user_app/features/account/presentation/profile_form.dart';
import 'package:user_app/features/account/presentation/sync_status_view.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/presentation/sign_out_dialog.dart';

/// The Account tab: who is signed in, the sync status and the settings. One column (M14), two in wide windows
/// (W13).
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  // Measured in W13.
  static const double _personWidth = 360;
  static const double _settingsWidth = 728;

  /// Our choice for tablets: in longer rows, name and value are too far apart.
  static const double _oneColumnWidth = 640;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isWide = MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;
    const settings = [_Preferences(), _Data(), _AppInfo()];

    return Scaffold(
      appBar: TabAppBar(title: l10n.tabAccount),
      body: SingleChildScrollView(
        child: SafeArea(
          top: false,
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: isWide
                ? const Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.contentPaddingWeb,
                      0,
                      AppSpacing.contentPaddingWeb,
                      AppSpacing.contentPaddingWeb,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.sectionGap,
                      children: [
                        SizedBox(
                          width: _personWidth,
                          child: _WideColumn([
                            _PersonColumn(),
                            SyncStatusCard(),
                          ]),
                        ),
                        Flexible(
                          child: SizedBox(
                            width: _settingsWidth,
                            child: _WideColumn(settings),
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox(
                    width: _oneColumnWidth,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.screenPaddingMobile,
                        0,
                        AppSpacing.screenPaddingMobile,
                        AppSpacing.screenPaddingMobile,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpacing.listGap,
                        children: [_PersonRow(), SyncStatusCard(), ...settings],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// One of the two columns of wide windows. Screen readers and the Tab key go through all of it before they go
/// on to the other one. Otherwise they would jump back and forth between the two, line by line.
class _WideColumn extends StatelessWidget {
  const _WideColumn(this.cards);

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    child: FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // Measured in W13.
        spacing: 20,
        children: cards,
      ),
    ),
  );
}

/// Who is signed in, as a row (M14).
class _PersonRow extends ConsumerWidget {
  const _PersonRow();

  // Measured in M14.
  static const double _avatar = 52;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final profile = ref.watch(currentProfileProvider);
    final name = profile?.displayName ?? '';

    return Card(
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.cardPadding,
          vertical: 10,
        ),
        child: Row(
          spacing: 14,
          children: [
            PersonAvatar(id: profile?.id ?? '', name: name, size: _avatar),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: text.titleLarge),
                  if (ref.watch(currentEmailProvider) case final email?)
                    Text(
                      email,
                      style: text.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => context.go(AppRoutes.editProfile),
              tooltip: AppLocalizations.of(context).editProfile,
              style: IconButton.styleFrom(
                backgroundColor: colors.muted,
                foregroundColor: colors.textPrimary,
                iconSize: AppSizes.iconSmall,
              ),
              icon: const Icon(AppIcons.edit),
            ),
          ],
        ),
      ),
    );
  }
}

/// Who is signed in, as a high card (W13).
class _PersonColumn extends ConsumerWidget {
  const _PersonColumn();

  // Measured in W13.
  static const double _avatar = 88;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final profile = ref.watch(currentProfileProvider);
    final name = profile?.displayName ?? '';

    return Card(
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Center(
              child: PersonAvatar(
                id: profile?.id ?? '',
                name: name,
                size: _avatar,
              ),
            ),
            Text(name, style: text.headlineSmall, textAlign: TextAlign.center),
            if (ref.watch(currentEmailProvider) case final email?)
              Text(
                email,
                style: text.bodySmall?.copyWith(
                  color: AppColors.of(context).textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            FilledButton.tonalIcon(
              onPressed: () => context.go(AppRoutes.editProfile),
              icon: const Icon(AppIcons.edit),
              label: Text(AppLocalizations.of(context).editProfile),
            ),
          ],
        ),
      ),
    );
  }
}

class _Preferences extends ConsumerWidget {
  const _Preferences();

  Future<void> _changeCurrency(
    BuildContext context,
    WidgetRef ref,
    String? selected,
  ) async {
    final currency = await chooseCurrency(context, ref, selected: selected);
    if (currency == null || !context.mounted) return;
    final isSaved = await saveProfile(
      ref.read(profileRepositoryProvider),
      defaultCurrency: currency,
    );
    if (isSaved || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).saveFailed)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final currency = ref.watch(
      currentProfileProvider.select((profile) => profile?.defaultCurrency),
    );

    return SettingsCard(
      title: l10n.preferences,
      children: [
        SettingsTile(
          icon: AppIcons.globe,
          label: l10n.language,
          value: languageLabel(l10n, ref.watch(appLanguageProvider)),
          onTap: () => chooseLanguage(context, ref),
        ),
        SettingsTile(
          icon: AppIcons.wallet,
          label: l10n.defaultCurrency,
          value: currency == null ? null : currencyShortLabel(currency),
          onTap: () => _changeCurrency(context, ref, currency),
        ),
      ],
    );
  }
}

class _Data extends ConsumerWidget {
  const _Data();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return SettingsCard(
      title: l10n.yourData,
      children: [
        SettingsTile(
          icon: AppIcons.link,
          label: l10n.licences,
          onTap: () => context.go(AppRoutes.licences),
        ),
        SettingsTile(
          icon: AppIcons.shield,
          label: l10n.signOutEverywhere,
          onTap: () => showSignOutDialog(context, ref, everywhere: true),
        ),
        SettingsTile(
          icon: AppIcons.logout,
          label: l10n.signOut,
          onTap: () => showSignOutDialog(context, ref),
        ),
      ],
    );
  }
}

class _AppInfo extends StatelessWidget {
  const _AppInfo();

  @override
  Widget build(BuildContext context) => Text(
    AppLocalizations.of(context).appInfo(appVersion),
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.of(context).textTertiary),
    textAlign: TextAlign.center,
  );
}
