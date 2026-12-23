import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('de'),
  ];

  /// The app's name. Never translated.
  ///
  /// In en, this message translates to:
  /// **'FairNex'**
  String get appTitle;

  /// Main navigation and page title: the user's groups
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get tabGroups;

  /// Main navigation and page title: the user's friends
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get tabFriends;

  /// Main navigation and page title: what happened recently
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get tabActivity;

  /// Main navigation and page title: the user's profile and settings
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get tabAccount;

  /// Shown when a web address or link leads nowhere
  ///
  /// In en, this message translates to:
  /// **'Page not found'**
  String get pageNotFound;

  /// Button on the page-not-found screen. Opens the Groups page
  ///
  /// In en, this message translates to:
  /// **'Go to Groups'**
  String get goToGroups;

  /// Title of the page that is shown instead of the app when the device lets it save nothing
  ///
  /// In en, this message translates to:
  /// **'FairNex cannot start'**
  String get startProblemTitle;

  /// Says what to do when the device lets the app save nothing
  ///
  /// In en, this message translates to:
  /// **'FairNex needs to save data on this device. If it is open in another tab, close that tab first. Otherwise allow saving data in the settings of your browser or phone. Then open FairNex again.'**
  String get startProblemText;

  /// Small text above an amount that the person next to it owes the user
  ///
  /// In en, this message translates to:
  /// **'owes you'**
  String get owesYou;

  /// Small text above an amount that the user owes the person next to it
  ///
  /// In en, this message translates to:
  /// **'you owe'**
  String get youOwe;

  /// Name of this language in the language itself, for the choice of the language
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageName;

  /// Slogan on the first page, below the name of the app
  ///
  /// In en, this message translates to:
  /// **'Split bills. Stay friends.'**
  String get welcomeTagline;

  /// The slogan as a large headline with a line break. Wide windows only
  ///
  /// In en, this message translates to:
  /// **'Split bills.\nStay friends.'**
  String get welcomeHeadline;

  /// Says next to the sign-in what the app does. Wide windows only. In a browser only an open tab works offline, so it does not promise more
  ///
  /// In en, this message translates to:
  /// **'Track shared costs with friends, flatmates and trips. When the connection drops, FairNex keeps working and syncs later.'**
  String get welcomeAbout;

  /// One of three advantages next to the sign-in
  ///
  /// In en, this message translates to:
  /// **'Exact splits, down to the cent'**
  String get welcomePointExact;

  /// One of three advantages next to the sign-in
  ///
  /// In en, this message translates to:
  /// **'Keeps working without a connection, syncs later'**
  String get welcomePointOffline;

  /// One of three advantages next to the sign-in
  ///
  /// In en, this message translates to:
  /// **'In English and German'**
  String get welcomePointLanguages;

  /// At the bottom of the panel next to the sign-in. AGPL-3.0 is the name of the licence
  ///
  /// In en, this message translates to:
  /// **'Free and open source · AGPL-3.0'**
  String get welcomeLicense;

  /// Marks the card with made-up people and amounts on the first page
  ///
  /// In en, this message translates to:
  /// **'Example'**
  String get exampleBadge;

  /// Screen readers say this instead of the made-up people and amounts
  ///
  /// In en, this message translates to:
  /// **'Example: a list that shows who owes whom'**
  String get exampleDescription;

  /// Made-up person on the example card
  ///
  /// In en, this message translates to:
  /// **'Alex'**
  String get exampleName1;

  /// Made-up group of the first person on the example card
  ///
  /// In en, this message translates to:
  /// **'Weekend away'**
  String get exampleGroup1;

  /// Made-up amount on the example card. The first person owes it
  ///
  /// In en, this message translates to:
  /// **'€18.50'**
  String get exampleAmount1;

  /// Made-up person on the example card
  ///
  /// In en, this message translates to:
  /// **'Kim'**
  String get exampleName2;

  /// Made-up group of the second person on the example card
  ///
  /// In en, this message translates to:
  /// **'Shared kitchen'**
  String get exampleGroup2;

  /// Made-up amount on the example card. The user owes it
  ///
  /// In en, this message translates to:
  /// **'€7.20'**
  String get exampleAmount2;

  /// Made-up person on the example card
  ///
  /// In en, this message translates to:
  /// **'Robin'**
  String get exampleName3;

  /// Made-up group of the third person on the example card
  ///
  /// In en, this message translates to:
  /// **'Film night'**
  String get exampleGroup3;

  /// Made-up amount on the example card. The third person owes it
  ///
  /// In en, this message translates to:
  /// **'€9.00'**
  String get exampleAmount3;

  /// Button on the first page. Leads to the page for the email address
  ///
  /// In en, this message translates to:
  /// **'Continue with email'**
  String get continueWithEmail;

  /// Title of the sign-in card in wide windows
  ///
  /// In en, this message translates to:
  /// **'Welcome to FairNex'**
  String get welcomeTitle;

  /// Below the title of the sign-in card. Both work the same way
  ///
  /// In en, this message translates to:
  /// **'Sign in or create a free account.'**
  String get welcomeSubtitle;

  /// Title of a note on the first page after the server has ended the session
  ///
  /// In en, this message translates to:
  /// **'You have been signed out'**
  String get sessionEndedTitle;

  /// Explains the note that the user was signed out
  ///
  /// In en, this message translates to:
  /// **'This happens, for example, when you sign out on all devices. Your data is still on this device. Sign in with the same address to see it again.'**
  String get sessionEndedText;

  /// Title of the first step of the sign-in
  ///
  /// In en, this message translates to:
  /// **'What is your email address?'**
  String get emailTitle;

  /// Name of the field for the email address
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// Example in the empty field for the email address
  ///
  /// In en, this message translates to:
  /// **'name@example.com'**
  String get emailExample;

  /// Explains the sign-in below the email address
  ///
  /// In en, this message translates to:
  /// **'No password needed. We email you a code that works once.'**
  String get emailNoPassword;

  /// Button that sends the mail with the sign-in code
  ///
  /// In en, this message translates to:
  /// **'Email me a code'**
  String get sendCode;

  /// Shown while a new code is on its way. Screen readers also say it for the first one
  ///
  /// In en, this message translates to:
  /// **'Sending the code'**
  String get sendingCode;

  /// Button below the email address after the server has refused another mail. Leads to the page for the code
  ///
  /// In en, this message translates to:
  /// **'I already have a code'**
  String get haveCode;

  /// Title of the second step of the sign-in
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get codeTitle;

  /// The email address follows in the next line
  ///
  /// In en, this message translates to:
  /// **'We sent a code with 8 digits to:'**
  String get codeSentTo;

  /// Name of the field for the code from the mail
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get codeLabel;

  /// Below the field for the code. People have to know beforehand that the last digit already sends it
  ///
  /// In en, this message translates to:
  /// **'The last digit signs you in. Valid for 10 minutes. No email? Look in your spam folder.'**
  String get codeHelp;

  /// Button that signs in with the code
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get confirmCode;

  /// Screen readers say this while the code is being checked
  ///
  /// In en, this message translates to:
  /// **'Checking the code'**
  String get confirmingCode;

  /// Button that sends another mail
  ///
  /// In en, this message translates to:
  /// **'Send a new code'**
  String get sendNewCode;

  /// On the button for a new code while the user has to wait
  ///
  /// In en, this message translates to:
  /// **'New code in {seconds} s'**
  String sendNewCodeIn(int seconds);

  /// Screen readers say this instead of the seconds on the button for a new code
  ///
  /// In en, this message translates to:
  /// **'You can send a new code in less than a minute'**
  String get sendNewCodeSoon;

  /// Shown after another mail was sent
  ///
  /// In en, this message translates to:
  /// **'We sent a new code. Only the newest one works.'**
  String get newCodeSent;

  /// Goes back to the step for the email address
  ///
  /// In en, this message translates to:
  /// **'Use another address'**
  String get useAnotherAddress;

  /// The server did not answer during the sign-in
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your internet and try again.'**
  String get signInOffline;

  /// The email address is incomplete, or the server does not accept it
  ///
  /// In en, this message translates to:
  /// **'This does not look like an email address. Check it for typos.'**
  String get signInInvalidEmail;

  /// The user pressed the button before the code was complete
  ///
  /// In en, this message translates to:
  /// **'The code has 8 digits. Some are still missing.'**
  String get signInIncompleteCode;

  /// The server refused the code. It does not say which of the two it is
  ///
  /// In en, this message translates to:
  /// **'This code is wrong or too old. Check the newest email or send a new code.'**
  String get signInWrongCode;

  /// The server refuses more mails or codes for a while
  ///
  /// In en, this message translates to:
  /// **'Too many tries in a short time. Wait a few minutes and try again.'**
  String get signInTooManyRequests;

  /// Any other problem during the sign-in
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again in a moment.'**
  String get signInUnknownProblem;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
