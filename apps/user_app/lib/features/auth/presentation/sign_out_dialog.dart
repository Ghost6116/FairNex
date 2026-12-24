import 'dart:async';

import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/features/auth/domain/sign_out.dart';

/// Sends what waits, and then asks whether to sign out of this device, or with [everywhere] of all devices.
///
/// The router closes the dialog as soon as this person does not use the device any more.
Future<void> showSignOutDialog(
  BuildContext context,
  WidgetRef ref, {
  bool everywhere = false,
}) async {
  // The second of two quick taps.
  if (ref.read(signOutProvider).isBusy) return;

  final signOut = ref.read(signOutProvider.notifier);
  unawaited(signOut.prepare());
  await showDialog<void>(
    context: context,
    builder: (context) => _SignOutDialog(everywhere: everywhere),
  );
  signOut.cancel();
}

class _SignOutDialog extends ConsumerStatefulWidget {
  const _SignOutDialog({required this.everywhere});

  final bool everywhere;

  @override
  ConsumerState<_SignOutDialog> createState() => _SignOutDialogState();
}

class _SignOutDialogState extends ConsumerState<_SignOutDialog> {
  /// Stays the same while the dialog fades out.
  SignOutState _shown = const SignOutSending();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final signOut = ref.read(signOutProvider.notifier);
    final state = ref.watch(signOutProvider);
    if (state is! SignOutIdle) _shown = state;

    void stay() => Navigator.pop(context);
    void leave() => unawaited(signOut.signOut(everywhere: widget.everywhere));

    final leaveAnyway = [
      FilledButton(
        onPressed: leave,
        style: AppButtonStyles.danger(context),
        child: _ButtonText(l10n.signOutAnyway),
      ),
      FilledButton(onPressed: stay, child: _ButtonText(l10n.staySignedIn)),
    ];

    final (:words, :actions) = switch (_shown) {
      SignOutSending() => (words: [l10n.signOutSending], actions: <Widget>[]),
      SignOutNothingLeft() => (
        words: [
          l10n.signOutText,
          if (widget.everywhere) l10n.signOutEverywhereText,
        ],
        actions: [
          OutlinedButton(
            onPressed: stay,
            child: _ButtonText(
              MaterialLocalizations.of(context).cancelButtonLabel,
            ),
          ),
          FilledButton(onPressed: leave, child: _ButtonText(l10n.signOut)),
        ],
      ),
      SignOutChangesLeft(:final waiting, :final rejected) => (
        words: [
          [
            if (waiting > 0) l10n.signOutWaiting(waiting),
            if (rejected > 0) l10n.signOutRejected(rejected),
            l10n.signOutLoses,
          ].join(' '),
          if (widget.everywhere) l10n.signOutEverywhereText,
        ],
        actions: leaveAnyway,
      ),
      SignOutUncounted() => (
        words: [
          l10n.signOutUncounted,
          if (widget.everywhere) l10n.signOutEverywhereText,
        ],
        actions: leaveAnyway,
      ),
      SignOutFailed() => (
        words: [l10n.signOutFailed],
        actions: [
          OutlinedButton(
            onPressed: stay,
            child: _ButtonText(l10n.staySignedIn),
          ),
          FilledButton(
            onPressed: () => unawaited(signOut.prepare()),
            child: _ButtonText(l10n.tryAgain),
          ),
        ],
      ),
      SignOutIdle() ||
      SignOutRunning() ||
      SignOutOthersStay() => (words: [l10n.signingOut], actions: <Widget>[]),
    };

    final title = widget.everywhere
        ? l10n.signOutEverywhereTitle
        : l10n.signOutTitle;
    final isLarge = hasLargeText(context);
    // Fixed at the lower end, the buttons would leave no room for the words. Nobody should be able to press
    // one without having seen what is lost.
    final doButtonsScroll = isLarge || MediaQuery.sizeOf(context).height < 500;

    return PopScope(
      canPop: !state.isBusy,
      child: AlertDialog(
        scrollable: true,
        // Otherwise screen readers call it "Alert".
        semanticLabel: title,
        // Measured in A06, the only small dialog of the designs.
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 520),
        insetPadding: const EdgeInsets.all(AppSpacing.formPaddingMobile),
        titlePadding: const EdgeInsets.fromLTRB(28, 28, 28, 0),
        contentPadding: EdgeInsets.fromLTRB(
          28,
          14,
          28,
          doButtonsScroll ? 28 : 0,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(28, 20, 28, 28),
        buttonPadding: const EdgeInsets.symmetric(horizontal: 12),
        // Without room for both next to each other, the main button is on top.
        actionsOverflowDirection: VerticalDirection.up,
        actionsOverflowButtonSpacing: 12,
        title: Semantics(
          header: true,
          child: Text(
            title,
            // In the normal style, a phone breaks "Abmelden?" before the question mark.
            style: isLarge ? Theme.of(context).textTheme.titleLarge : null,
          ),
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 20,
          children: [
            Semantics(
              // Another state is read aloud, also when some of its words are the same.
              key: ValueKey(_shown.runtimeType),
              container: true,
              liveRegion: true,
              child: Row(
                spacing: 16,
                children: [
                  if (actions.isEmpty)
                    const ExcludeSemantics(child: CircularProgressIndicator()),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [for (final text in words) Text(text)],
                    ),
                  ),
                ],
              ),
            ),
            if (doButtonsScroll && actions.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: actions.reversed.toList(),
              ),
          ],
        ),
        actions: doButtonsScroll ? null : actions,
      ),
    );
  }
}

/// Large text needs two lines, also in the middle of the button.
class _ButtonText extends StatelessWidget {
  const _ButtonText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, textAlign: TextAlign.center);
}
