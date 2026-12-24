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

  /// Error at the code, when somebody was asked to sign in again but used the address of another account
  ///
  /// In en, this message translates to:
  /// **'This is another account. To use it here, go back and sign out first. Then ask for a new code.'**
  String get signInAnotherPerson;

  /// Any other problem during the sign-in
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again in a moment.'**
  String get signInUnknownProblem;

  /// Choice in the list of languages: the app speaks the language of the phone or browser
  ///
  /// In en, this message translates to:
  /// **'Same as this device'**
  String get languageOfDevice;

  /// Name of a currency by its ISO 4217 code, from the Unicode CLDR (Intl.DisplayNames in Node). A test checks that no currency is missing
  ///
  /// In en, this message translates to:
  /// **'{code, select, AED{United Arab Emirates Dirham} AFN{Afghan Afghani} ALL{Albanian Lek} AMD{Armenian Dram} AOA{Angolan Kwanza} ARS{Argentine Peso} AUD{Australian Dollar} AWG{Aruban Florin} AZN{Azerbaijani Manat} BAM{Bosnia-Herzegovina Convertible Mark} BBD{Barbadian Dollar} BDT{Bangladeshi Taka} BHD{Bahraini Dinar} BIF{Burundian Franc} BMD{Bermudan Dollar} BND{Brunei Dollar} BOB{Bolivian Boliviano} BRL{Brazilian Real} BSD{Bahamian Dollar} BTN{Bhutanese Ngultrum} BWP{Botswanan Pula} BYN{Belarusian Ruble} BZD{Belize Dollar} CAD{Canadian Dollar} CDF{Congolese Franc} CHF{Swiss Franc} CLP{Chilean Peso} CNY{Chinese Yuan} COP{Colombian Peso} CRC{Costa Rican Colón} CUP{Cuban Peso} CVE{Cape Verdean Escudo} CZK{Czech Koruna} DJF{Djiboutian Franc} DKK{Danish Krone} DOP{Dominican Peso} DZD{Algerian Dinar} EGP{Egyptian Pound} ERN{Eritrean Nakfa} ETB{Ethiopian Birr} EUR{Euro} FJD{Fijian Dollar} FKP{Falkland Islands Pound} GBP{British Pound} GEL{Georgian Lari} GHS{Ghanaian Cedi} GIP{Gibraltar Pound} GMD{Gambian Dalasi} GNF{Guinean Franc} GTQ{Guatemalan Quetzal} GYD{Guyanaese Dollar} HKD{Hong Kong Dollar} HNL{Honduran Lempira} HTG{Haitian Gourde} HUF{Hungarian Forint} IDR{Indonesian Rupiah} ILS{Israeli New Shekel} INR{Indian Rupee} IQD{Iraqi Dinar} IRR{Iranian Rial} ISK{Icelandic Króna} JMD{Jamaican Dollar} JOD{Jordanian Dinar} JPY{Japanese Yen} KES{Kenyan Shilling} KGS{Kyrgystani Som} KHR{Cambodian Riel} KMF{Comorian Franc} KPW{North Korean Won} KRW{South Korean Won} KWD{Kuwaiti Dinar} KYD{Cayman Islands Dollar} KZT{Kazakhstani Tenge} LAK{Laotian Kip} LBP{Lebanese Pound} LKR{Sri Lankan Rupee} LRD{Liberian Dollar} LSL{Lesotho Loti} LYD{Libyan Dinar} MAD{Moroccan Dirham} MDL{Moldovan Leu} MGA{Malagasy Ariary} MKD{Macedonian Denar} MMK{Myanmar Kyat} MNT{Mongolian Tugrik} MOP{Macanese Pataca} MRU{Mauritanian Ouguiya} MUR{Mauritian Rupee} MVR{Maldivian Rufiyaa} MWK{Malawian Kwacha} MXN{Mexican Peso} MYR{Malaysian Ringgit} MZN{Mozambican Metical} NAD{Namibian Dollar} NGN{Nigerian Naira} NIO{Nicaraguan Córdoba} NOK{Norwegian Krone} NPR{Nepalese Rupee} NZD{New Zealand Dollar} OMR{Omani Rial} PAB{Panamanian Balboa} PEN{Peruvian Sol} PGK{Papua New Guinean Kina} PHP{Philippine Peso} PKR{Pakistani Rupee} PLN{Polish Zloty} PYG{Paraguayan Guarani} QAR{Qatari Riyal} RON{Romanian Leu} RSD{Serbian Dinar} RUB{Russian Ruble} RWF{Rwandan Franc} SAR{Saudi Riyal} SBD{Solomon Islands Dollar} SCR{Seychellois Rupee} SDG{Sudanese Pound} SEK{Swedish Krona} SGD{Singapore Dollar} SHP{St. Helena Pound} SLE{Sierra Leonean Leone} SOS{Somali Shilling} SRD{Surinamese Dollar} SSP{South Sudanese Pound} STN{São Tomé & Príncipe Dobra} SVC{Salvadoran Colón} SYP{Syrian Pound} SZL{Swazi Lilangeni} THB{Thai Baht} TJS{Tajikistani Somoni} TMT{Turkmenistani Manat} TND{Tunisian Dinar} TOP{Tongan Pa’anga} TRY{Turkish Lira} TTD{Trinidad & Tobago Dollar} TWD{New Taiwan Dollar} TZS{Tanzanian Shilling} UAH{Ukrainian Hryvnia} UGX{Ugandan Shilling} USD{US Dollar} UYU{Uruguayan Peso} UZS{Uzbekistani Som} VED{Bolívar Soberano} VES{Venezuelan Bolívar} VND{Vietnamese Dong} VUV{Vanuatu Vatu} WST{Samoan Tala} XAF{Central African CFA Franc} XCD{East Caribbean Dollar} XCG{Caribbean Guilder} XOF{West African CFA Franc} XPF{CFP Franc} YER{Yemeni Rial} ZAR{South African Rand} ZMW{Zambian Kwacha} ZWG{Zimbabwean Gold} other{{code}}}'**
  String currencyName(String code);

  /// Button that signs this device out
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// The device could not even write down that the user signs out, so the user is still signed in
  ///
  /// In en, this message translates to:
  /// **'That did not work. Allow FairNex to save data on this device, then try again.'**
  String get signOutFailed;

  /// On the page that says that FairNex cannot start, above the button for signing out. Only when the local database is the problem
  ///
  /// In en, this message translates to:
  /// **'If that does not help, you can sign out. Your data is then deleted from this device. Changes that were not sent yet are lost. Everything else stays in your account.'**
  String get startProblemSignOut;

  /// Title of a note on the first page after a sign-out, when another tab still has the data open
  ///
  /// In en, this message translates to:
  /// **'Close the other FairNex tabs'**
  String get dataInUseTitle;

  /// Explains the note about the other tabs. They are the tabs from the title
  ///
  /// In en, this message translates to:
  /// **'As soon as they are closed, your data is deleted from this browser.'**
  String get dataInUseText;

  /// Title of a note on the first page after a sign-out, when the data could not be deleted
  ///
  /// In en, this message translates to:
  /// **'Your data is still on this device'**
  String get dataNotDeletedTitle;

  /// Explains the note that data is left on the device
  ///
  /// In en, this message translates to:
  /// **'FairNex could not delete it yet and keeps trying. If this message stays, close FairNex and open it again.'**
  String get dataNotDeletedText;

  /// Title of a note on the first page after signing out on all devices, when the server did not confirm it
  ///
  /// In en, this message translates to:
  /// **'Your other devices are still signed in'**
  String get othersSignedInTitle;

  /// Says what to do when the other devices are still signed in
  ///
  /// In en, this message translates to:
  /// **'The server did not confirm the sign-out. Sign in again and choose “Sign out on all devices” once more.'**
  String get othersSignedInText;

  /// Title of the page after the first sign-in
  ///
  /// In en, this message translates to:
  /// **'Set up your profile'**
  String get profileSetupTitle;

  /// Below the title of the page after the first sign-in
  ///
  /// In en, this message translates to:
  /// **'This is how friends see you. You can change it later in Account.'**
  String get profileSetupText;

  /// Shown next to a turning ring, right after a sign-in on a new device
  ///
  /// In en, this message translates to:
  /// **'Loading your profile'**
  String get profileLoading;

  /// Title of the page that waits for the profile, when the server does not answer
  ///
  /// In en, this message translates to:
  /// **'FairNex needs the internet once to load your profile'**
  String get profileOfflineTitle;

  /// Explains why FairNex needs a connection now. In a browser only an open tab works offline, so it does not promise more
  ///
  /// In en, this message translates to:
  /// **'After that it keeps working when the connection drops.'**
  String get profileOfflineText;

  /// The server answers but cannot do everything right now. Title of a page, and a sync status
  ///
  /// In en, this message translates to:
  /// **'The server is busy'**
  String get serverBusy;

  /// Follows the words that say that the server is busy
  ///
  /// In en, this message translates to:
  /// **'FairNex tries again by itself.'**
  String get serverBusyText;

  /// Title of the page that waits for the profile, when the saved sign-in is not valid any more
  ///
  /// In en, this message translates to:
  /// **'Sign in again to load your profile'**
  String get profileSignInAgainTitle;

  /// Button that leads to the sign-in for somebody whose saved sign-in is not valid any more
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get signInAgain;

  /// Link below the sign-in for somebody who is still signed in and only had to sign in again. It leads back to their page
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// Title of the page that is shown when the account of the user is disabled
  ///
  /// In en, this message translates to:
  /// **'This account is disabled'**
  String get accountDisabledTitle;

  /// Says what the user can do when the account is disabled
  ///
  /// In en, this message translates to:
  /// **'You can sign out and sign in with another address.'**
  String get accountDisabledText;

  /// Button that asks the server once more
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// What screen readers call the button "Try again" of the sync status. It has to contain the words of the button
  ///
  /// In en, this message translates to:
  /// **'Try again to sync'**
  String get tryAgainToSync;

  /// What screen readers call the button "Try again" for a change that the server did not accept. It has to contain the words of the button
  ///
  /// In en, this message translates to:
  /// **'Try again to save the change'**
  String get tryAgainToSave;

  /// Screen readers say this while the app asks the server once more
  ///
  /// In en, this message translates to:
  /// **'Trying again'**
  String get tryingAgain;

  /// Name of the field for the name that friends see
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get nameLabel;

  /// The user wants to go on without a name
  ///
  /// In en, this message translates to:
  /// **'Enter your name.'**
  String get nameEmpty;

  /// The name has more characters than the server takes
  ///
  /// In en, this message translates to:
  /// **'Your name can have at most {max} characters.'**
  String nameTooLong(int max);

  /// Below the email address in the profile, which cannot be changed there
  ///
  /// In en, this message translates to:
  /// **'You sign in with this address. Friends do not see it.'**
  String get emailHelp;

  /// Name of a setting: the currency that FairNex suggests for new groups
  ///
  /// In en, this message translates to:
  /// **'Default currency'**
  String get defaultCurrency;

  /// In the empty field for the currency
  ///
  /// In en, this message translates to:
  /// **'Choose a currency'**
  String get chooseCurrency;

  /// The user wants to go on without a currency
  ///
  /// In en, this message translates to:
  /// **'Choose the currency that you use most.'**
  String get currencyMissing;

  /// Name of the search field above the list of currencies
  ///
  /// In en, this message translates to:
  /// **'Search by name or code'**
  String get searchCurrency;

  /// Shown when no currency fits what was typed
  ///
  /// In en, this message translates to:
  /// **'No currency found.'**
  String get currencyNotFound;

  /// Name of the setting for the language of the app
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// Button that finishes the profile of somebody new
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// Button that saves a form
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Screen readers say this while a form is being saved
  ///
  /// In en, this message translates to:
  /// **'Saving'**
  String get saving;

  /// The device could not save what the user has entered
  ///
  /// In en, this message translates to:
  /// **'That did not work. FairNex could not save it on this device. Try again.'**
  String get saveFailed;

  /// Button on the Account page, and title of the form that it opens
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get editProfile;

  /// Title of the settings on the Account page
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferences;

  /// Title of a section on the Account page: licences and signing out
  ///
  /// In en, this message translates to:
  /// **'Your data'**
  String get yourData;

  /// Opens the list of the free software that FairNex uses
  ///
  /// In en, this message translates to:
  /// **'Open-source licences'**
  String get licences;

  /// Shown next to a turning ring while the list of the licences is read
  ///
  /// In en, this message translates to:
  /// **'Loading the licences'**
  String get licencesLoading;

  /// In place of the list of the licences. A browser loads it from the internet
  ///
  /// In en, this message translates to:
  /// **'The licences could not be loaded. Check your internet and try again.'**
  String get licencesFailed;

  /// At the end of the Account page. AGPL-3.0 is the name of the licence
  ///
  /// In en, this message translates to:
  /// **'FairNex {version} · Open source (AGPL-3.0)'**
  String appInfo(String version);

  /// Sync status: the server has everything, and so has this device
  ///
  /// In en, this message translates to:
  /// **'All changes synced'**
  String get syncUpToDate;

  /// Sync status: it is sending and loading right now
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncRunning;

  /// Sync status: the server does not answer
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get syncOffline;

  /// Explains the status "Offline" when nothing waits to be sent
  ///
  /// In en, this message translates to:
  /// **'FairNex keeps working and syncs when the connection is back.'**
  String get syncOfflineText;

  /// Follows a sync status such as "Offline"
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 change waits on this device.} other{{count} changes wait on this device.}}'**
  String syncWaiting(int count);

  /// Sync status: the saved sign-in is not valid any more
  ///
  /// In en, this message translates to:
  /// **'Sign in again to sync'**
  String get syncSignInAgain;

  /// Explains the status that asks for another sign-in
  ///
  /// In en, this message translates to:
  /// **'Until then, nothing is sent or loaded.'**
  String get syncSignInAgainText;

  /// Explains the status that says that the account is disabled
  ///
  /// In en, this message translates to:
  /// **'Nothing is sent or loaded any more. You still see what is on this device.'**
  String get syncDisabledText;

  /// Sync status: the server does not accept some changes, so only this user sees them
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 change is not saved for the others} other{{count} changes are not saved for the others}}'**
  String syncRejected(int count);

  /// Says which change the server does not accept. The buttons "Try again" and "Discard" follow
  ///
  /// In en, this message translates to:
  /// **'The server did not accept the change to your profile.'**
  String get syncRejectedProfile;

  /// Button that gives up a change that the server does not accept
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// The last sync was less than a minute ago
  ///
  /// In en, this message translates to:
  /// **'Last sync just now'**
  String get lastSyncNow;

  /// When the last sync was
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Last sync 1 minute ago} other{Last sync {count} minutes ago}}'**
  String lastSyncMinutes(int count);

  /// When the last sync was
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Last sync 1 hour ago} other{Last sync {count} hours ago}}'**
  String lastSyncHours(int count);

  /// When the last sync was
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Last sync 1 day ago} other{Last sync {count} days ago}}'**
  String lastSyncDays(int count);

  /// Button that ends the sign-in on every device of the user
  ///
  /// In en, this message translates to:
  /// **'Sign out on all devices'**
  String get signOutEverywhere;

  /// Title of the question before a sign-out
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get signOutTitle;

  /// Title of the question before a sign-out on every device
  ///
  /// In en, this message translates to:
  /// **'Sign out on all devices?'**
  String get signOutEverywhereTitle;

  /// Says what a sign-out does
  ///
  /// In en, this message translates to:
  /// **'The data on this device will be deleted. It stays in your account.'**
  String get signOutText;

  /// Says what a sign-out on all devices does on the others, and what it does not do
  ///
  /// In en, this message translates to:
  /// **'Your other devices then show the sign-in page, at the latest about an hour after they are online. What is stored there is not deleted. A device that already asks you to sign in again keeps showing your data.'**
  String get signOutEverywhereText;

  /// First sentence of the warning before a sign-out
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 change is not in your account yet.} other{{count} changes are not in your account yet.}}'**
  String signOutWaiting(int count);

  /// First or second sentence of the warning before a sign-out
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{The server did not accept 1 change.} other{The server did not accept {count} changes.}}'**
  String signOutRejected(int count);

  /// Last sentences of the warning before a sign-out. The changes from the sentences before are lost
  ///
  /// In en, this message translates to:
  /// **'If you sign out now, this is lost. Everything else stays in your account.'**
  String get signOutLoses;

  /// Warning before a sign-out when the changes on this device cannot be read
  ///
  /// In en, this message translates to:
  /// **'FairNex cannot tell whether all your changes are in your account yet. If you sign out now, changes that are missing there are lost.'**
  String get signOutUncounted;

  /// Button that closes the question before a sign-out
  ///
  /// In en, this message translates to:
  /// **'Stay signed in'**
  String get staySignedIn;

  /// Button that signs out although changes are lost
  ///
  /// In en, this message translates to:
  /// **'Sign out anyway'**
  String get signOutAnyway;

  /// Shown next to a turning ring before the question whether to sign out
  ///
  /// In en, this message translates to:
  /// **'Sending your last changes'**
  String get signOutSending;

  /// Shown next to a turning ring during a sign-out
  ///
  /// In en, this message translates to:
  /// **'Signing out'**
  String get signingOut;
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
