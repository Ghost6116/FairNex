// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'FairNex Admin';

  @override
  String get brandName => 'FairNex';

  @override
  String get adminBadge => 'Admin';

  @override
  String get signInTitle => 'Sign in to FairNex Admin';

  @override
  String get signInNotReady =>
      'For the FairNex team only. Signing in is not possible yet. It comes with a later version.';

  @override
  String get overviewTitle => 'Overview';

  @override
  String get pageNotFound => 'Page not found';

  @override
  String get goToSignIn => 'Go to sign-in';
}
