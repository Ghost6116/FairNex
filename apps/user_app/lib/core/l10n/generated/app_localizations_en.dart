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
      'FairNex needs to save data on this device. If it is open in another tab, close that tab first. Otherwise allow saving data in the settings of your browser or phone. Then open FairNex again.';

  @override
  String get owesYou => 'owes you';

  @override
  String get youOwe => 'you owe';

  @override
  String get languageName => 'English';

  @override
  String get welcomeTagline => 'Split bills. Stay friends.';

  @override
  String get welcomeHeadline => 'Split bills.\nStay friends.';

  @override
  String get welcomeAbout =>
      'Track shared costs with friends, flatmates and trips. When the connection drops, FairNex keeps working and syncs later.';

  @override
  String get welcomePointExact => 'Exact splits, down to the cent';

  @override
  String get welcomePointOffline =>
      'Keeps working without a connection, syncs later';

  @override
  String get welcomePointLanguages => 'In English and German';

  @override
  String get welcomeLicense => 'Free and open source · AGPL-3.0';

  @override
  String get exampleBadge => 'Example';

  @override
  String get exampleDescription => 'Example: a list that shows who owes whom';

  @override
  String get exampleName1 => 'Alex';

  @override
  String get exampleGroup1 => 'Weekend away';

  @override
  String get exampleAmount1 => '€18.50';

  @override
  String get exampleName2 => 'Kim';

  @override
  String get exampleGroup2 => 'Shared kitchen';

  @override
  String get exampleAmount2 => '€7.20';

  @override
  String get exampleName3 => 'Robin';

  @override
  String get exampleGroup3 => 'Film night';

  @override
  String get exampleAmount3 => '€9.00';

  @override
  String get continueWithEmail => 'Continue with email';

  @override
  String get welcomeTitle => 'Welcome to FairNex';

  @override
  String get welcomeSubtitle => 'Sign in or create a free account.';

  @override
  String get sessionEndedTitle => 'You have been signed out';

  @override
  String get sessionEndedText =>
      'This happens, for example, when you sign out on all devices. Your data is still on this device. Sign in with the same address to see it again.';

  @override
  String get emailTitle => 'What is your email address?';

  @override
  String get emailLabel => 'Email';

  @override
  String get emailExample => 'name@example.com';

  @override
  String get emailNoPassword =>
      'No password needed. We email you a code that works once.';

  @override
  String get sendCode => 'Email me a code';

  @override
  String get sendingCode => 'Sending the code';

  @override
  String get haveCode => 'I already have a code';

  @override
  String get codeTitle => 'Check your email';

  @override
  String get codeSentTo => 'We sent a code with 8 digits to:';

  @override
  String get codeLabel => 'Code';

  @override
  String get codeHelp =>
      'The last digit signs you in. Valid for 10 minutes. No email? Look in your spam folder.';

  @override
  String get confirmCode => 'Sign in';

  @override
  String get confirmingCode => 'Checking the code';

  @override
  String get sendNewCode => 'Send a new code';

  @override
  String sendNewCodeIn(int seconds) {
    return 'New code in $seconds s';
  }

  @override
  String get sendNewCodeSoon => 'You can send a new code in less than a minute';

  @override
  String get newCodeSent => 'We sent a new code. Only the newest one works.';

  @override
  String get useAnotherAddress => 'Use another address';

  @override
  String get signInOffline =>
      'No connection. Check your internet and try again.';

  @override
  String get signInInvalidEmail =>
      'This does not look like an email address. Check it for typos.';

  @override
  String get signInIncompleteCode =>
      'The code has 8 digits. Some are still missing.';

  @override
  String get signInWrongCode =>
      'This code is wrong or too old. Check the newest email or send a new code.';

  @override
  String get signInTooManyRequests =>
      'Too many tries in a short time. Wait a few minutes and try again.';

  @override
  String get signInUnknownProblem =>
      'Something went wrong. Try again in a moment.';
}
