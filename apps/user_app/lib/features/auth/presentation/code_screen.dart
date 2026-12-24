import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/router/app_routes.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/auth_repository.dart';
import 'package:user_app/features/auth/domain/sign_in_code.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';
import 'package:user_app/features/auth/presentation/sign_in_flow.dart';
import 'package:user_app/features/auth/presentation/sign_in_problem_text.dart';
import 'package:user_app/features/auth/presentation/sign_in_step.dart';

/// Step 2 of the sign-in: asks for the code from the mail. After that the route guard opens the page
/// that the person wanted.
class CodeScreen extends ConsumerStatefulWidget {
  const CodeScreen({super.key});

  @override
  ConsumerState<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends ConsumerState<CodeScreen> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  late final AuthRepository _auth;

  /// Keeps the focus when a wider or narrower window moves the field.
  final _field = GlobalKey();

  var _isConfirming = false;
  String Function(AppLocalizations)? _codeError;
  var _codeErrors = 0;

  var _isSendingAgain = false;
  var _isSentAgain = false;
  SignInProblem? _sendProblem;

  @override
  void initState() {
    super.initState();
    _auth = ref.read(authRepositoryProvider);
  }

  @override
  void dispose() {
    // For the browser's own "back", which does not ask this page.
    _auth.cancelSignIn();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Whoever goes back while the code is being checked wants another address, or nothing at all.
  void _goBack() {
    _auth.cancelSignIn();
    context.goToStep(AppRoutes.welcomeEmail);
  }

  void _onChanged(String code) {
    if (_codeError != null) setState(() => _codeError = null);
    if (code.length == SignInCode.length) _confirm();
  }

  Future<void> _confirm() async {
    if (_isConfirming) return;
    if (_code.text.length < SignInCode.length) {
      _showCodeError((l10n) => l10n.signInIncompleteCode);
      return;
    }
    final code = _code.text;
    setState(() {
      _isConfirming = true;
      _codeError = null;
    });
    try {
      // When it works, the page stays busy until the route guard leaves it.
      await ref.read(signInFlowProvider.notifier).confirmCode(code);
    } on SignInFailure catch (failure) {
      if (!mounted) return;
      setState(() => _isConfirming = false);
      if (_code.text != code) {
        // Corrected meanwhile, so the answer is not about what stands there now.
        _onChanged(_code.text);
        return;
      }
      _showCodeError(failure.problem.text);
      // The next digit or paste replaces the refused code.
      _code.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _code.text.length,
      );
    }
  }

  void _showCodeError(String Function(AppLocalizations) error) {
    setState(() {
      _codeError = error;
      _codeErrors++;
    });
  }

  Future<void> _sendAgain(String address) async {
    if (_isSendingAgain) return;
    setState(() {
      _isSendingAgain = true;
      _isSentAgain = false;
      _sendProblem = null;
    });
    SignInProblem? problem;
    try {
      await ref.read(signInFlowProvider.notifier).sendCode(address);
    } on SignInFailure catch (failure) {
      problem = failure.problem;
    }
    if (!mounted) return;
    setState(() {
      _isSendingAgain = false;
      _isSentAgain = problem == null;
      _sendProblem = problem;
      if (problem == null) _codeError = null;
    });
    if (problem != null) return;
    // The new code makes the old one useless.
    _code.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final SentCode(:address, :secondsToWait) = ref.watch(signInFlowProvider);
    final canSendAgain =
        secondsToWait == 0 && !_isSendingAgain && !_isConfirming;
    final news = _isSendingAgain
        ? l10n.sendingCode
        : _isSentAgain
        ? l10n.newCodeSent
        : _sendProblem?.text(l10n);

    return PopScope(
      // The page below this one is the welcome page, but the step before is the email address.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: SignInStep(
        title: l10n.codeTitle,
        button: ProgressButton(
          label: l10n.confirmCode,
          busyLabel: l10n.confirmingCode,
          isBusy: _isConfirming,
          onPressed: _confirm,
        ),
        links: [
          Column(
            children: [
              TextButton(
                onPressed: canSendAgain ? () => _sendAgain(address!) : null,
                style: TextButton.styleFrom(
                  // Readable while it counts down.
                  disabledForegroundColor: colors.textTertiary,
                ),
                child: secondsToWait == 0
                    ? Text(l10n.sendNewCode, textAlign: TextAlign.center)
                    : Text(
                        l10n.sendNewCodeIn(secondsToWait),
                        // Without the seconds: some screen readers would read out every change.
                        semanticsLabel: l10n.sendNewCodeSoon,
                        textAlign: TextAlign.center,
                      ),
              ),
              if (news != null)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(
                    news,
                    style: text.bodySmall?.copyWith(
                      color: _sendProblem == null
                          ? colors.textSecondary
                          : colors.negative,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              TextButton(
                onPressed: _goBack,
                child: Text(
                  l10n.useAnotherAddress,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ],
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.codeSentTo,
                style: text.bodyLarge?.copyWith(color: colors.textSecondary),
              ),
              Text(address ?? '', style: text.titleSmall),
            ],
          ),
          LabeledField(
            key: _field,
            label: l10n.codeLabel,
            helperText: l10n.codeHelp,
            errorText: _codeError?.call(l10n),
            errorCount: _codeErrors,
            controller: _code,
            focusNode: _focus,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            // A pasted "4815 1623" or "4815-1623" is fine too.
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: SignInCode.length,
            autocorrect: false,
            autofocus: true,
            onChanged: _onChanged,
            onSubmitted: (_) => _confirm(),
          ),
        ],
      ),
    );
  }
}
