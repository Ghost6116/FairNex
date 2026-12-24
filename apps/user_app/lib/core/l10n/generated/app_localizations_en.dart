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
  String get signInAnotherPerson =>
      'This is another account. To use it here, go back and sign out first. Then ask for a new code.';

  @override
  String get signInUnknownProblem =>
      'Something went wrong. Try again in a moment.';

  @override
  String get languageOfDevice => 'Same as this device';

  @override
  String currencyName(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'AED': 'United Arab Emirates Dirham',
      'AFN': 'Afghan Afghani',
      'ALL': 'Albanian Lek',
      'AMD': 'Armenian Dram',
      'AOA': 'Angolan Kwanza',
      'ARS': 'Argentine Peso',
      'AUD': 'Australian Dollar',
      'AWG': 'Aruban Florin',
      'AZN': 'Azerbaijani Manat',
      'BAM': 'Bosnia-Herzegovina Convertible Mark',
      'BBD': 'Barbadian Dollar',
      'BDT': 'Bangladeshi Taka',
      'BHD': 'Bahraini Dinar',
      'BIF': 'Burundian Franc',
      'BMD': 'Bermudan Dollar',
      'BND': 'Brunei Dollar',
      'BOB': 'Bolivian Boliviano',
      'BRL': 'Brazilian Real',
      'BSD': 'Bahamian Dollar',
      'BTN': 'Bhutanese Ngultrum',
      'BWP': 'Botswanan Pula',
      'BYN': 'Belarusian Ruble',
      'BZD': 'Belize Dollar',
      'CAD': 'Canadian Dollar',
      'CDF': 'Congolese Franc',
      'CHF': 'Swiss Franc',
      'CLP': 'Chilean Peso',
      'CNY': 'Chinese Yuan',
      'COP': 'Colombian Peso',
      'CRC': 'Costa Rican Colón',
      'CUP': 'Cuban Peso',
      'CVE': 'Cape Verdean Escudo',
      'CZK': 'Czech Koruna',
      'DJF': 'Djiboutian Franc',
      'DKK': 'Danish Krone',
      'DOP': 'Dominican Peso',
      'DZD': 'Algerian Dinar',
      'EGP': 'Egyptian Pound',
      'ERN': 'Eritrean Nakfa',
      'ETB': 'Ethiopian Birr',
      'EUR': 'Euro',
      'FJD': 'Fijian Dollar',
      'FKP': 'Falkland Islands Pound',
      'GBP': 'British Pound',
      'GEL': 'Georgian Lari',
      'GHS': 'Ghanaian Cedi',
      'GIP': 'Gibraltar Pound',
      'GMD': 'Gambian Dalasi',
      'GNF': 'Guinean Franc',
      'GTQ': 'Guatemalan Quetzal',
      'GYD': 'Guyanaese Dollar',
      'HKD': 'Hong Kong Dollar',
      'HNL': 'Honduran Lempira',
      'HTG': 'Haitian Gourde',
      'HUF': 'Hungarian Forint',
      'IDR': 'Indonesian Rupiah',
      'ILS': 'Israeli New Shekel',
      'INR': 'Indian Rupee',
      'IQD': 'Iraqi Dinar',
      'IRR': 'Iranian Rial',
      'ISK': 'Icelandic Króna',
      'JMD': 'Jamaican Dollar',
      'JOD': 'Jordanian Dinar',
      'JPY': 'Japanese Yen',
      'KES': 'Kenyan Shilling',
      'KGS': 'Kyrgystani Som',
      'KHR': 'Cambodian Riel',
      'KMF': 'Comorian Franc',
      'KPW': 'North Korean Won',
      'KRW': 'South Korean Won',
      'KWD': 'Kuwaiti Dinar',
      'KYD': 'Cayman Islands Dollar',
      'KZT': 'Kazakhstani Tenge',
      'LAK': 'Laotian Kip',
      'LBP': 'Lebanese Pound',
      'LKR': 'Sri Lankan Rupee',
      'LRD': 'Liberian Dollar',
      'LSL': 'Lesotho Loti',
      'LYD': 'Libyan Dinar',
      'MAD': 'Moroccan Dirham',
      'MDL': 'Moldovan Leu',
      'MGA': 'Malagasy Ariary',
      'MKD': 'Macedonian Denar',
      'MMK': 'Myanmar Kyat',
      'MNT': 'Mongolian Tugrik',
      'MOP': 'Macanese Pataca',
      'MRU': 'Mauritanian Ouguiya',
      'MUR': 'Mauritian Rupee',
      'MVR': 'Maldivian Rufiyaa',
      'MWK': 'Malawian Kwacha',
      'MXN': 'Mexican Peso',
      'MYR': 'Malaysian Ringgit',
      'MZN': 'Mozambican Metical',
      'NAD': 'Namibian Dollar',
      'NGN': 'Nigerian Naira',
      'NIO': 'Nicaraguan Córdoba',
      'NOK': 'Norwegian Krone',
      'NPR': 'Nepalese Rupee',
      'NZD': 'New Zealand Dollar',
      'OMR': 'Omani Rial',
      'PAB': 'Panamanian Balboa',
      'PEN': 'Peruvian Sol',
      'PGK': 'Papua New Guinean Kina',
      'PHP': 'Philippine Peso',
      'PKR': 'Pakistani Rupee',
      'PLN': 'Polish Zloty',
      'PYG': 'Paraguayan Guarani',
      'QAR': 'Qatari Riyal',
      'RON': 'Romanian Leu',
      'RSD': 'Serbian Dinar',
      'RUB': 'Russian Ruble',
      'RWF': 'Rwandan Franc',
      'SAR': 'Saudi Riyal',
      'SBD': 'Solomon Islands Dollar',
      'SCR': 'Seychellois Rupee',
      'SDG': 'Sudanese Pound',
      'SEK': 'Swedish Krona',
      'SGD': 'Singapore Dollar',
      'SHP': 'St. Helena Pound',
      'SLE': 'Sierra Leonean Leone',
      'SOS': 'Somali Shilling',
      'SRD': 'Surinamese Dollar',
      'SSP': 'South Sudanese Pound',
      'STN': 'São Tomé & Príncipe Dobra',
      'SVC': 'Salvadoran Colón',
      'SYP': 'Syrian Pound',
      'SZL': 'Swazi Lilangeni',
      'THB': 'Thai Baht',
      'TJS': 'Tajikistani Somoni',
      'TMT': 'Turkmenistani Manat',
      'TND': 'Tunisian Dinar',
      'TOP': 'Tongan Pa’anga',
      'TRY': 'Turkish Lira',
      'TTD': 'Trinidad & Tobago Dollar',
      'TWD': 'New Taiwan Dollar',
      'TZS': 'Tanzanian Shilling',
      'UAH': 'Ukrainian Hryvnia',
      'UGX': 'Ugandan Shilling',
      'USD': 'US Dollar',
      'UYU': 'Uruguayan Peso',
      'UZS': 'Uzbekistani Som',
      'VED': 'Bolívar Soberano',
      'VES': 'Venezuelan Bolívar',
      'VND': 'Vietnamese Dong',
      'VUV': 'Vanuatu Vatu',
      'WST': 'Samoan Tala',
      'XAF': 'Central African CFA Franc',
      'XCD': 'East Caribbean Dollar',
      'XCG': 'Caribbean Guilder',
      'XOF': 'West African CFA Franc',
      'XPF': 'CFP Franc',
      'YER': 'Yemeni Rial',
      'ZAR': 'South African Rand',
      'ZMW': 'Zambian Kwacha',
      'ZWG': 'Zimbabwean Gold',
      'other': '$code',
    });
    return '$_temp0';
  }

  @override
  String get signOut => 'Sign out';

  @override
  String get signOutFailed =>
      'That did not work. Allow FairNex to save data on this device, then try again.';

  @override
  String get startProblemSignOut =>
      'If that does not help, you can sign out. Your data is then deleted from this device. Changes that were not sent yet are lost. Everything else stays in your account.';

  @override
  String get dataInUseTitle => 'Close the other FairNex tabs';

  @override
  String get dataInUseText =>
      'As soon as they are closed, your data is deleted from this browser.';

  @override
  String get dataNotDeletedTitle => 'Your data is still on this device';

  @override
  String get dataNotDeletedText =>
      'FairNex could not delete it yet and keeps trying. If this message stays, close FairNex and open it again.';

  @override
  String get othersSignedInTitle => 'Your other devices are still signed in';

  @override
  String get othersSignedInText =>
      'The server did not confirm the sign-out. Sign in again and choose “Sign out on all devices” once more.';

  @override
  String get profileSetupTitle => 'Set up your profile';

  @override
  String get profileSetupText =>
      'This is how friends see you. You can change it later in Account.';

  @override
  String get profileLoading => 'Loading your profile';

  @override
  String get profileOfflineTitle =>
      'FairNex needs the internet once to load your profile';

  @override
  String get profileOfflineText =>
      'After that it keeps working when the connection drops.';

  @override
  String get serverBusy => 'The server is busy';

  @override
  String get serverBusyText => 'FairNex tries again by itself.';

  @override
  String get profileSignInAgainTitle => 'Sign in again to load your profile';

  @override
  String get signInAgain => 'Sign in again';

  @override
  String get notNow => 'Not now';

  @override
  String get accountDisabledTitle => 'This account is disabled';

  @override
  String get accountDisabledText =>
      'You can sign out and sign in with another address.';

  @override
  String get tryAgain => 'Try again';

  @override
  String get tryAgainToSync => 'Try again to sync';

  @override
  String get tryAgainToSave => 'Try again to save the change';

  @override
  String get tryingAgain => 'Trying again';

  @override
  String get nameLabel => 'Full name';

  @override
  String get nameEmpty => 'Enter your name.';

  @override
  String nameTooLong(int max) {
    return 'Your name can have at most $max characters.';
  }

  @override
  String get emailHelp =>
      'You sign in with this address. Friends do not see it.';

  @override
  String get defaultCurrency => 'Default currency';

  @override
  String get chooseCurrency => 'Choose a currency';

  @override
  String get currencyMissing => 'Choose the currency that you use most.';

  @override
  String get searchCurrency => 'Search by name or code';

  @override
  String get currencyNotFound => 'No currency found.';

  @override
  String get language => 'Language';

  @override
  String get continueButton => 'Continue';

  @override
  String get save => 'Save';

  @override
  String get saving => 'Saving';

  @override
  String get saveFailed =>
      'That did not work. FairNex could not save it on this device. Try again.';

  @override
  String get editProfile => 'Edit profile';

  @override
  String get preferences => 'Preferences';

  @override
  String get yourData => 'Your data';

  @override
  String get licences => 'Open-source licences';

  @override
  String get licencesLoading => 'Loading the licences';

  @override
  String get licencesFailed =>
      'The licences could not be loaded. Check your internet and try again.';

  @override
  String appInfo(String version) {
    return 'FairNex $version · Open source (AGPL-3.0)';
  }

  @override
  String get syncUpToDate => 'All changes synced';

  @override
  String get syncRunning => 'Syncing…';

  @override
  String get syncOffline => 'Offline';

  @override
  String get syncOfflineText =>
      'FairNex keeps working and syncs when the connection is back.';

  @override
  String syncWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes wait on this device.',
      one: '1 change waits on this device.',
    );
    return '$_temp0';
  }

  @override
  String get syncSignInAgain => 'Sign in again to sync';

  @override
  String get syncSignInAgainText => 'Until then, nothing is sent or loaded.';

  @override
  String get syncDisabledText =>
      'Nothing is sent or loaded any more. You still see what is on this device.';

  @override
  String syncRejected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes are not saved for the others',
      one: '1 change is not saved for the others',
    );
    return '$_temp0';
  }

  @override
  String get syncRejectedProfile =>
      'The server did not accept the change to your profile.';

  @override
  String get discard => 'Discard';

  @override
  String get lastSyncNow => 'Last sync just now';

  @override
  String lastSyncMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Last sync $count minutes ago',
      one: 'Last sync 1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String lastSyncHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Last sync $count hours ago',
      one: 'Last sync 1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String lastSyncDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Last sync $count days ago',
      one: 'Last sync 1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get signOutEverywhere => 'Sign out on all devices';

  @override
  String get signOutTitle => 'Sign out?';

  @override
  String get signOutEverywhereTitle => 'Sign out on all devices?';

  @override
  String get signOutText =>
      'The data on this device will be deleted. It stays in your account.';

  @override
  String get signOutEverywhereText =>
      'Your other devices then show the sign-in page, at the latest about an hour after they are online. What is stored there is not deleted. A device that already asks you to sign in again keeps showing your data.';

  @override
  String signOutWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes are not in your account yet.',
      one: '1 change is not in your account yet.',
    );
    return '$_temp0';
  }

  @override
  String signOutRejected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The server did not accept $count changes.',
      one: 'The server did not accept 1 change.',
    );
    return '$_temp0';
  }

  @override
  String get signOutLoses =>
      'If you sign out now, this is lost. Everything else stays in your account.';

  @override
  String get signOutUncounted =>
      'FairNex cannot tell whether all your changes are in your account yet. If you sign out now, changes that are missing there are lost.';

  @override
  String get staySignedIn => 'Stay signed in';

  @override
  String get signOutAnyway => 'Sign out anyway';

  @override
  String get signOutSending => 'Sending your last changes';

  @override
  String get signingOut => 'Signing out';
}
