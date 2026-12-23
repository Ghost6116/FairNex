import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/features/auth/domain/account_state.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';
import 'package:user_app/features/auth/presentation/session_ended_notice.dart';
import 'package:user_app/features/auth/presentation/sign_in_flow.dart';
import 'package:user_app/features/auth/presentation/sign_in_problem_text.dart';
import 'package:user_app/features/auth/presentation/sign_in_step.dart';
import 'package:user_app/features/auth/presentation/welcome_shell.dart';

/// Step 1 of the sign-in: asks for the email address and sends the code there.
class EmailScreen extends ConsumerStatefulWidget {
  const EmailScreen({this.autofocus = true, super.key});

  /// Whether the person can type at once.
  final bool autofocus;

  @override
  ConsumerState<EmailScreen> createState() => _EmailScreenState();
}

class _EmailScreenState extends ConsumerState<EmailScreen> {
  // After "Use another address" there is often only a typing error to correct.
  late final _email = TextEditingController(
    text: ref.read(signInFlowProvider.notifier).typedEmail,
  );
  final _focus = FocusNode();

  /// Keeps the focus when a wider or narrower window moves the field.
  final _field = GlobalKey();
  var _isSending = false;
  SignInProblem? _problem;
  var _problems = 0;

  @override
  void dispose() {
    _email.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_isSending) return;
    setState(() {
      _isSending = true;
      _problem = null;
    });
    SignInProblem? problem;
    try {
      await ref.read(signInFlowProvider.notifier).sendCode(_email.text);
    } on SignInFailure catch (failure) {
      problem = failure.problem;
    }
    if (!mounted) return;
    setState(() {
      _isSending = false;
      _problem = problem;
      if (problem != null) _problems++;
    });
    // After "Back" the page is still there while it slides out. Its answer must not open another one.
    if (!(ModalRoute.isCurrentOf(context) ?? false)) return;
    if (problem == null) {
      context.goToStep(AppRoutes.welcomeCode);
    } else {
      _focus.requestFocus();
    }
  }

  void _useEarlierCode() {
    ref.read(signInFlowProvider.notifier).useEarlierCode(_email.text);
    context.goToStep(AppRoutes.welcomeCode);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasPanel = hasWelcomePanel(context);
    final hasEnded =
        ref.watch(currentAccountProvider) ==
        const SignedOut(endedByServer: true);
    final noPassword = Text(
      l10n.emailNoPassword,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: AppColors.of(context).textTertiary),
    );

    return SignInStep(
      title: hasPanel ? l10n.welcomeTitle : l10n.emailTitle,
      button: ProgressButton(
        label: l10n.sendCode,
        busyLabel: l10n.sendingCode,
        isBusy: _isSending,
        onPressed: _send,
        icon: AppIcons.mail,
      ),
      links: [
        // A restart of the app has lost where the last code went, or its answer never came.
        if (_problem == SignInProblem.tooManyRequests)
          TextButton(
            onPressed: _useEarlierCode,
            child: Text(l10n.haveCode, textAlign: TextAlign.center),
          ),
        if (hasPanel) noPassword,
      ],
      children: [
        // On phones the page before this one has just said it.
        if (hasPanel && hasEnded)
          const SessionEndedNotice()
        else if (hasPanel)
          Text(
            l10n.welcomeSubtitle,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: AppColors.of(context).textSecondary),
          ),
        LabeledField(
          key: _field,
          label: l10n.emailLabel,
          hintText: l10n.emailExample,
          helperText: hasPanel ? null : l10n.emailNoPassword,
          errorText: _problem?.text(l10n),
          errorCount: _problems,
          controller: _email,
          focusNode: _focus,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.send,
          autofillHints: const [AutofillHints.email],
          autocorrect: false,
          autofocus: widget.autofocus,
          onChanged: (email) {
            ref.read(signInFlowProvider.notifier).typedEmail = email;
            if (_problem != null) setState(() => _problem = null);
          },
          onSubmitted: (_) => _send(),
        ),
      ],
    );
  }
}
