// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'FairNex';

  @override
  String get tabGroups => 'Groups';

  @override
  String get tabFriends => 'Friends';

  @override
  String get tabActivity => 'Activity';

  @override
  String get tabAccount => 'Account';

  @override
  String get pageNotFound => 'Page not found';

  @override
  String get goToGroups => 'Go to Groups';

  @override
  String get startProblemTitle => 'FairNex cannot start';

  @override
  String get startProblemText =>
      'FairNex needs to save data on this device. Allow it in the settings of your browser or phone, then open FairNex again.';
}
