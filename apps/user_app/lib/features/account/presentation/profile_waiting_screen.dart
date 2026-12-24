import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/message_page.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/auth/presentation/sign_in_step.dart';
import 'package:user_app/features/auth/presentation/sign_out_dialog.dart';

/// Shown until the profile is there. Only a device that has never got it from the server shows more than an
/// empty page for a moment.
class ProfileWaitingScreen extends ConsumerStatefulWidget {
  const ProfileWaitingScreen({super.key});

  @override
  ConsumerState<ProfileWaitingScreen> createState() =>
      _ProfileWaitingScreenState();
}

class _ProfileWaitingScreenState extends ConsumerState<ProfileWaitingScreen> {
  /// Reading the profile from the device is much faster. Without this, words would flash up at every start.
  static const _untilWords = Duration(milliseconds: 500);

  /// Whatever the reason is, nobody has to look at a turning ring for longer without a way out.
  static const _untilButtons = Duration(seconds: 5);

  late final List<Timer> _timers;
  var _isLong = false;
  var _isVeryLong = false;
  var _isTryingAgain = false;

  /// How the last sync ended. It stays on the page while the next one runs: the app tries again every few
  /// seconds, and the page would change back and forth.
  SyncPhase? _lastResult;

  @override
  void initState() {
    super.initState();
    _timers = [
      Timer(_untilWords, () => setState(() => _isLong = true)),
      Timer(_untilButtons, () => setState(() => _isVeryLong = true)),
    ];
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    super.dispose();
  }

  Future<void> _tryAgain() async {
    setState(() => _isTryingAgain = true);
    await ref.read(syncRunnerProvider)?.syncNow();
    if (mounted) setState(() => _isTryingAgain = false);
  }

  @override
  Widget build(BuildContext context) {
    final phase = ref.watch(
      currentSyncStatusProvider.select((status) => status.phase),
    );
    if (phase != SyncPhase.syncing) _lastResult = phase;
    if (!_isLong) return const Scaffold();

    final l10n = AppLocalizations.of(context);
    final tryAgain = ProgressButton(
      label: l10n.tryAgain,
      busyLabel: l10n.tryingAgain,
      isBusy: _isTryingAgain,
      onPressed: _tryAgain,
    );
    // With the question: perhaps the database is only slow, and changes wait in it.
    final signOut = OutlinedButton(
      onPressed: () => showSignOutDialog(context, ref),
      child: Text(l10n.signOut),
    );
    return switch (_lastResult) {
      SyncPhase.offline => MessagePage(
        title: l10n.profileOfflineTitle,
        text: l10n.profileOfflineText,
        actions: [tryAgain, signOut],
        isLive: true,
      ),
      SyncPhase.delayed => MessagePage(
        title: l10n.serverBusy,
        text: l10n.serverBusyText,
        actions: [tryAgain, signOut],
        isLive: true,
      ),
      SyncPhase.signInAgain => MessagePage(
        title: l10n.profileSignInAgainTitle,
        actions: [
          FilledButton(
            onPressed: context.signInAgain,
            child: Text(l10n.signInAgain, textAlign: TextAlign.center),
          ),
          signOut,
        ],
        isLive: true,
      ),
      SyncPhase.accountDisabled => MessagePage(
        title: l10n.accountDisabledTitle,
        text: l10n.accountDisabledText,
        actions: [signOut],
        isLive: true,
      ),
      null || SyncPhase.syncing || SyncPhase.upToDate => _Loading(
        actions: _isVeryLong ? [tryAgain, signOut] : const [],
      ),
    };
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.actions});

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.formPaddingMobile),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: FormFrame.maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sectionGap,
              children: [
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Column(
                    spacing: AppSpacing.listGap,
                    children: [
                      const ExcludeSemantics(
                        child: CircularProgressIndicator(),
                      ),
                      Text(
                        AppLocalizations.of(context).profileLoading,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                if (actions.isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: actions,
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
