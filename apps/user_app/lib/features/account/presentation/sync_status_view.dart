import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/sync/shown_sync_status.dart';
import 'package:user_app/core/sync/sync_providers.dart';
import 'package:user_app/core/sync/sync_status.dart';
import 'package:user_app/features/auth/presentation/sign_in_step.dart';

/// Icon, meaning and name of a phase. The colour is never the only sign.
({IconData icon, StatusTone tone, String title}) _look(
  AppLocalizations l10n,
  SyncPhase phase,
) => switch (phase) {
  SyncPhase.upToDate => (
    icon: AppIcons.check,
    tone: StatusTone.positive,
    title: l10n.syncUpToDate,
  ),
  SyncPhase.syncing => (
    icon: AppIcons.sync,
    tone: StatusTone.neutral,
    title: l10n.syncRunning,
  ),
  SyncPhase.offline => (
    icon: AppIcons.offline,
    tone: StatusTone.neutral,
    title: l10n.syncOffline,
  ),
  SyncPhase.delayed => (
    icon: AppIcons.info,
    tone: StatusTone.neutral,
    title: l10n.serverBusy,
  ),
  SyncPhase.signInAgain => (
    icon: AppIcons.warning,
    tone: StatusTone.negative,
    title: l10n.syncSignInAgain,
  ),
  SyncPhase.accountDisabled => (
    icon: AppIcons.warning,
    tone: StatusTone.negative,
    title: l10n.accountDisabledTitle,
  ),
};

/// Whether changes stay on the device until something happens.
bool _isStuck(SyncStatus status) =>
    status.waiting > 0 &&
    !const [SyncPhase.upToDate, SyncPhase.syncing].contains(status.phase);

/// The sync status in one line, for the side panel (W13).
class SyncStatusLine extends ConsumerWidget {
  const SyncStatusLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(shownSyncStatusProvider);
    if (status.rejected.isNotEmpty) {
      return StatusLine(
        icon: AppIcons.warning,
        text: l10n.syncRejected(status.rejected.length),
        tone: StatusTone.negative,
      );
    }

    final look = _look(l10n, status.phase);
    return StatusLine(
      icon: look.icon,
      text: [
        look.title,
        if (_isStuck(status))
          l10n.syncWaiting(status.waiting)
        else if (status.phase == SyncPhase.delayed)
          l10n.serverBusyText,
      ].join('. '),
      tone: look.tone,
    );
  }
}

/// The sync status on the Account page, with what the person can do about it.
class SyncStatusCard extends ConsumerStatefulWidget {
  const SyncStatusCard({super.key});

  @override
  ConsumerState<SyncStatusCard> createState() => _SyncStatusCardState();
}

/// What the person has pressed.
enum _Action { tryAgain, tryAgainToSave, discard }

class _SyncStatusCardState extends ConsumerState<SyncStatusCard> {
  /// Long enough for the result to reach the page.
  static const _untilQuiet = Duration(seconds: 2);

  final _focus = FocusNode();

  /// What is going on because of a press.
  _Action? _running;

  /// Whether a screen reader says what the card shows. The status also changes by itself, and nobody has to
  /// do anything then. After a press, the person waits for the result.
  var _speaks = false;
  Timer? _quiet;

  @override
  void dispose() {
    _quiet?.cancel();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _run(_Action action, Future<void>? Function() work) async {
    if (_running != null) return;
    // The button goes away or does nothing for a moment. From here, Tab leads on to what follows it.
    if (_focus.hasFocus) _focus.requestFocus();
    _quiet?.cancel();
    setState(() {
      _running = action;
      _speaks = true;
    });
    await work();
    if (!mounted) return;
    setState(() => _running = null);
    _quiet = Timer(_untilQuiet, () => setState(() => _speaks = false));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(shownSyncStatusProvider);
    // Otherwise a short try would change nothing on the page, and look as if the button did nothing.
    final phase = _running == null ? status.phase : SyncPhase.syncing;
    final look = _look(l10n, phase);
    final minutes = ref.watch(minutesSinceLastSyncProvider);
    final lastSync = minutes == null ? null : _lastSync(l10n, minutes);
    final waiting = _isStuck(status) ? l10n.syncWaiting(status.waiting) : null;
    final runner = ref.watch(syncRunnerProvider);

    return Focus(
      focusNode: _focus,
      skipTraversal: true,
      includeSemantics: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.listGap,
        children: [
          for (final change in status.rejected)
            _RejectedCard(
              onTryAgain: () =>
                  _run(_Action.tryAgainToSave, () => runner?.retry(change)),
              onDiscard: () =>
                  _run(_Action.discard, () => runner?.discard(change)),
            ),
          // Not everything is synced when the server has refused something.
          if (phase != SyncPhase.upToDate || status.rejected.isEmpty)
            Semantics(
              container: true,
              liveRegion: _speaks || look.tone == StatusTone.negative,
              child: StatusCard(
                icon: look.icon,
                tone: look.tone,
                title: look.title,
                text: switch (phase) {
                  SyncPhase.upToDate || SyncPhase.syncing => lastSync,
                  SyncPhase.offline => _lines([
                    waiting ?? l10n.syncOfflineText,
                    lastSync,
                  ]),
                  SyncPhase.delayed => _lines([
                    waiting,
                    l10n.serverBusyText,
                    lastSync,
                  ]),
                  SyncPhase.signInAgain => _lines([
                    waiting,
                    l10n.syncSignInAgainText,
                  ]),
                  SyncPhase.accountDisabled => _lines([
                    waiting,
                    l10n.syncDisabledText,
                  ]),
                },
                actions: switch (phase) {
                  SyncPhase.offline || SyncPhase.delayed => [
                    _SmallButton(
                      label: l10n.tryAgain,
                      semanticsLabel: l10n.tryAgainToSync,
                      onPressed: () =>
                          _run(_Action.tryAgain, () => runner?.syncNow()),
                    ),
                  ],
                  SyncPhase.syncing when _running == _Action.tryAgain => [
                    _SmallButton(label: l10n.tryingAgain, onPressed: null),
                  ],
                  SyncPhase.signInAgain => [
                    _SmallButton(
                      label: l10n.signInAgain,
                      onPressed: context.signInAgain,
                    ),
                  ],
                  _ => const [],
                },
              ),
            ),
        ],
      ),
    );
  }

  static String _lines(List<String?> sentences) =>
      sentences.nonNulls.join('\n');

  static String _lastSync(AppLocalizations l10n, int minutes) =>
      switch (minutes) {
        < 1 => l10n.lastSyncNow,
        < 60 => l10n.lastSyncMinutes(minutes),
        < 24 * 60 => l10n.lastSyncHours(minutes ~/ 60),
        _ => l10n.lastSyncDays(minutes ~/ (24 * 60)),
      };
}

/// A change that the server does not accept. The person decides what happens with it.
class _RejectedCard extends StatelessWidget {
  const _RejectedCard({required this.onTryAgain, required this.onDiscard});

  final VoidCallback onTryAgain;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Semantics(
      container: true,
      liveRegion: true,
      child: StatusCard(
        icon: AppIcons.warning,
        tone: StatusTone.negative,
        title: l10n.syncRejected(1),
        // The profile is the only thing so far that the server can refuse.
        text: l10n.syncRejectedProfile,
        actions: [
          _SmallButton(
            label: l10n.tryAgain,
            semanticsLabel: l10n.tryAgainToSave,
            onPressed: onTryAgain,
          ),
          _SmallButton(label: l10n.discard, onPressed: onDiscard),
        ],
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.label,
    required this.onPressed,
    this.semanticsLabel,
  });

  final String label;

  /// What a screen reader says instead of [label], where two buttons have the same one.
  final String? semanticsLabel;

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: AppButtonStyles.small(context),
    child: Text(
      label,
      semanticsLabel: semanticsLabel,
      // Large text needs two lines.
      textAlign: TextAlign.center,
    ),
  );
}
