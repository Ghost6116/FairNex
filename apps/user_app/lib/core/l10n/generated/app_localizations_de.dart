// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'FairNex';

  @override
  String get tabGroups => 'Gruppen';

  @override
  String get tabFriends => 'Freunde';

  @override
  String get tabActivity => 'Aktivität';

  @override
  String get tabAccount => 'Konto';

  @override
  String get pageNotFound => 'Seite nicht gefunden';

  @override
  String get goToGroups => 'Zu den Gruppen';

  @override
  String get startProblemTitle => 'FairNex kann nicht starten';

  @override
  String get startProblemText =>
      'FairNex muss auf diesem Gerät Daten speichern. Erlaube das in den Einstellungen deines Browsers oder Handys und öffne FairNex dann noch einmal.';
}
