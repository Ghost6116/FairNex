import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';

/// Says what went wrong and what to do now.
extension SignInProblemText on SignInProblem {
  String text(AppLocalizations l10n) => switch (this) {
    SignInProblem.offline => l10n.signInOffline,
    SignInProblem.invalidEmail => l10n.signInInvalidEmail,
    SignInProblem.wrongOrExpiredCode => l10n.signInWrongCode,
    SignInProblem.tooManyRequests => l10n.signInTooManyRequests,
    SignInProblem.anotherPerson => l10n.signInAnotherPerson,
    SignInProblem.unknown => l10n.signInUnknownProblem,
  };
}
