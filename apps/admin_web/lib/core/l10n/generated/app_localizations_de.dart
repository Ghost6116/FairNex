// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'FairNex Admin';

  @override
  String get brandName => 'FairNex';

  @override
  String get adminBadge => 'Admin';

  @override
  String get signInTitle => 'Bei FairNex Admin anmelden';

  @override
  String get signInNotReady =>
      'Nur für das FairNex-Team. Die Anmeldung ist noch nicht möglich. Sie kommt mit einer späteren Version.';

  @override
  String get overviewTitle => 'Übersicht';

  @override
  String get pageNotFound => 'Seite nicht gefunden';

  @override
  String get goToSignIn => 'Zur Anmeldung';
}
