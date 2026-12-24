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
      'FairNex muss auf diesem Gerät Daten speichern. Wenn es noch in einem anderen Tab offen ist, schließe zuerst diesen Tab. Erlaube sonst das Speichern in den Einstellungen deines Browsers oder Handys. Öffne FairNex dann noch einmal.';

  @override
  String get owesYou => 'schuldet dir';

  @override
  String get youOwe => 'du schuldest';

  @override
  String get languageName => 'Deutsch';

  @override
  String get welcomeTagline => 'Kosten teilen. Freunde bleiben.';

  @override
  String get welcomeHeadline => 'Kosten teilen.\nFreunde bleiben.';

  @override
  String get welcomeAbout =>
      'Behalte gemeinsame Kosten im Blick: mit Freunden, in der WG und auf Reisen. Ohne Verbindung läuft FairNex weiter und synchronisiert später.';

  @override
  String get welcomePointExact => 'Auf den Cent genau aufgeteilt';

  @override
  String get welcomePointOffline =>
      'Läuft ohne Verbindung weiter, synchronisiert später';

  @override
  String get welcomePointLanguages => 'Auf Deutsch und Englisch';

  @override
  String get welcomeLicense => 'Kostenlos und Open Source · AGPL-3.0';

  @override
  String get exampleBadge => 'Beispiel';

  @override
  String get exampleDescription =>
      'Beispiel: eine Liste, die zeigt, wer wem Geld schuldet';

  @override
  String get exampleName1 => 'Alex';

  @override
  String get exampleGroup1 => 'Wochenende am See';

  @override
  String get exampleAmount1 => '18,50 €';

  @override
  String get exampleName2 => 'Kim';

  @override
  String get exampleGroup2 => 'WG-Küche';

  @override
  String get exampleAmount2 => '7,20 €';

  @override
  String get exampleName3 => 'Robin';

  @override
  String get exampleGroup3 => 'Filmabend';

  @override
  String get exampleAmount3 => '9,00 €';

  @override
  String get continueWithEmail => 'Weiter mit E-Mail';

  @override
  String get welcomeTitle => 'Willkommen bei FairNex';

  @override
  String get welcomeSubtitle =>
      'Melde dich an oder erstelle ein kostenloses Konto.';

  @override
  String get sessionEndedTitle => 'Du wurdest abgemeldet';

  @override
  String get sessionEndedText =>
      'Das passiert zum Beispiel, wenn du dich auf allen Geräten abmeldest. Deine Daten sind noch auf diesem Gerät. Melde dich mit derselben Adresse an, dann siehst du sie wieder.';

  @override
  String get emailTitle => 'Wie lautet deine E-Mail-Adresse?';

  @override
  String get emailLabel => 'E-Mail-Adresse';

  @override
  String get emailExample => 'name@example.com';

  @override
  String get emailNoPassword =>
      'Kein Passwort nötig. Wir schicken dir einen Einmal-Code.';

  @override
  String get sendCode => 'Code per E-Mail senden';

  @override
  String get sendingCode => 'Der Code wird gesendet';

  @override
  String get haveCode => 'Ich habe schon einen Code';

  @override
  String get codeTitle => 'Schau in deine E-Mails';

  @override
  String get codeSentTo => 'Wir haben einen Code mit 8 Ziffern geschickt an:';

  @override
  String get codeLabel => 'Code';

  @override
  String get codeHelp =>
      'Mit der letzten Ziffer wirst du angemeldet. 10 Minuten gültig. Keine E-Mail da? Schau auch im Spam-Ordner nach.';

  @override
  String get confirmCode => 'Anmelden';

  @override
  String get confirmingCode => 'Der Code wird geprüft';

  @override
  String get sendNewCode => 'Neuen Code senden';

  @override
  String sendNewCodeIn(int seconds) {
    return 'Neuer Code in $seconds s';
  }

  @override
  String get sendNewCodeSoon =>
      'In weniger als einer Minute kannst du einen neuen Code senden';

  @override
  String get newCodeSent =>
      'Wir haben einen neuen Code geschickt. Nur der neueste gilt.';

  @override
  String get useAnotherAddress => 'Andere Adresse verwenden';

  @override
  String get signInOffline =>
      'Keine Verbindung. Prüfe dein Internet und versuch es noch einmal.';

  @override
  String get signInInvalidEmail =>
      'Das sieht nicht nach einer E-Mail-Adresse aus. Prüfe sie auf Tippfehler.';

  @override
  String get signInIncompleteCode =>
      'Der Code hat 8 Ziffern. Es fehlen noch welche.';

  @override
  String get signInWrongCode =>
      'Dieser Code ist falsch oder zu alt. Schau in die neueste E-Mail oder sende einen neuen Code.';

  @override
  String get signInTooManyRequests =>
      'Zu viele Versuche in kurzer Zeit. Warte ein paar Minuten und versuch es noch einmal.';

  @override
  String get signInAnotherPerson =>
      'Das ist ein anderes Konto. Wenn du es hier nutzen willst, geh zurück und melde dich zuerst ab. Fordere dann einen neuen Code an.';

  @override
  String get signInUnknownProblem =>
      'Etwas ist schiefgelaufen. Versuch es gleich noch einmal.';

  @override
  String get languageOfDevice => 'Wie auf diesem Gerät';

  @override
  String currencyName(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'AED': 'VAE-Dirham',
      'AFN': 'Afghanischer Afghani',
      'ALL': 'Albanischer Lek',
      'AMD': 'Armenischer Dram',
      'AOA': 'Angolanischer Kwanza',
      'ARS': 'Argentinischer Peso',
      'AUD': 'Australischer Dollar',
      'AWG': 'Aruba-Florin',
      'AZN': 'Aserbaidschan-Manat',
      'BAM': 'Konvertible Mark Bosnien und Herzegowina',
      'BBD': 'Barbados-Dollar',
      'BDT': 'Bangladesch-Taka',
      'BHD': 'Bahrain-Dinar',
      'BIF': 'Burundi-Franc',
      'BMD': 'Bermuda-Dollar',
      'BND': 'Brunei-Dollar',
      'BOB': 'Bolivianischer Boliviano',
      'BRL': 'Brasilianischer Real',
      'BSD': 'Bahamas-Dollar',
      'BTN': 'Bhutan-Ngultrum',
      'BWP': 'Botswanischer Pula',
      'BYN': 'Weißrussischer Rubel',
      'BZD': 'Belize-Dollar',
      'CAD': 'Kanadischer Dollar',
      'CDF': 'Kongo-Franc',
      'CHF': 'Schweizer Franken',
      'CLP': 'Chilenischer Peso',
      'CNY': 'Renminbi Yuan',
      'COP': 'Kolumbianischer Peso',
      'CRC': 'Costa-Rica-Colón',
      'CUP': 'Kubanischer Peso',
      'CVE': 'Cabo-Verde-Escudo',
      'CZK': 'Tschechische Krone',
      'DJF': 'Dschibuti-Franc',
      'DKK': 'Dänische Krone',
      'DOP': 'Dominikanischer Peso',
      'DZD': 'Algerischer Dinar',
      'EGP': 'Ägyptisches Pfund',
      'ERN': 'Eritreischer Nakfa',
      'ETB': 'Äthiopischer Birr',
      'EUR': 'Euro',
      'FJD': 'Fidschi-Dollar',
      'FKP': 'Falkland-Pfund',
      'GBP': 'Britisches Pfund',
      'GEL': 'Georgischer Lari',
      'GHS': 'Ghanaischer Cedi',
      'GIP': 'Gibraltar-Pfund',
      'GMD': 'Gambia-Dalasi',
      'GNF': 'Guinea-Franc',
      'GTQ': 'Guatemaltekischer Quetzal',
      'GYD': 'Guyana-Dollar',
      'HKD': 'Hongkong-Dollar',
      'HNL': 'Honduras-Lempira',
      'HTG': 'Haitianische Gourde',
      'HUF': 'Ungarischer Forint',
      'IDR': 'Indonesische Rupiah',
      'ILS': 'Israelischer Neuer Schekel',
      'INR': 'Indische Rupie',
      'IQD': 'Irakischer Dinar',
      'IRR': 'Iranischer Rial',
      'ISK': 'Isländische Krone',
      'JMD': 'Jamaika-Dollar',
      'JOD': 'Jordanischer Dinar',
      'JPY': 'Japanischer Yen',
      'KES': 'Kenia-Schilling',
      'KGS': 'Kirgisischer Som',
      'KHR': 'Kambodschanischer Riel',
      'KMF': 'Komoren-Franc',
      'KPW': 'Nordkoreanischer Won',
      'KRW': 'Südkoreanischer Won',
      'KWD': 'Kuwait-Dinar',
      'KYD': 'Kaiman-Dollar',
      'KZT': 'Kasachischer Tenge',
      'LAK': 'Laotischer Kip',
      'LBP': 'Libanesisches Pfund',
      'LKR': 'Sri-Lanka-Rupie',
      'LRD': 'Liberianischer Dollar',
      'LSL': 'Loti',
      'LYD': 'Libyscher Dinar',
      'MAD': 'Marokkanischer Dirham',
      'MDL': 'Moldau-Leu',
      'MGA': 'Madagaskar-Ariary',
      'MKD': 'Mazedonischer Denar',
      'MMK': 'Myanmarischer Kyat',
      'MNT': 'Mongolischer Tögrög',
      'MOP': 'Macao-Pataca',
      'MRU': 'Mauretanischer Ouguiya',
      'MUR': 'Mauritius-Rupie',
      'MVR': 'Malediven-Rufiyaa',
      'MWK': 'Malawi-Kwacha',
      'MXN': 'Mexikanischer Peso',
      'MYR': 'Malaysischer Ringgit',
      'MZN': 'Mosambikanischer Metical',
      'NAD': 'Namibia-Dollar',
      'NGN': 'Nigerianischer Naira',
      'NIO': 'Nicaragua-Córdoba',
      'NOK': 'Norwegische Krone',
      'NPR': 'Nepalesische Rupie',
      'NZD': 'Neuseeland-Dollar',
      'OMR': 'Omanischer Rial',
      'PAB': 'Panamaischer Balboa',
      'PEN': 'Peruanischer Sol',
      'PGK': 'Papua-neuguineischer Kina',
      'PHP': 'Philippinischer Peso',
      'PKR': 'Pakistanische Rupie',
      'PLN': 'Polnischer Złoty',
      'PYG': 'Paraguayischer Guaraní',
      'QAR': 'Katar-Riyal',
      'RON': 'Rumänischer Leu',
      'RSD': 'Serbischer Dinar',
      'RUB': 'Russischer Rubel',
      'RWF': 'Ruanda-Franc',
      'SAR': 'Saudi-Rial',
      'SBD': 'Salomonen-Dollar',
      'SCR': 'Seychellen-Rupie',
      'SDG': 'Sudanesisches Pfund',
      'SEK': 'Schwedische Krone',
      'SGD': 'Singapur-Dollar',
      'SHP': 'St.-Helena-Pfund',
      'SLE': 'Sierra-leonischer Leone',
      'SOS': 'Somalia-Schilling',
      'SRD': 'Suriname-Dollar',
      'SSP': 'Südsudanesisches Pfund',
      'STN': 'São-toméischer Dobra',
      'SVC': 'El Salvador Colon',
      'SYP': 'Syrisches Pfund',
      'SZL': 'Swasiländischer Lilangeni',
      'THB': 'Thailändischer Baht',
      'TJS': 'Tadschikistan-Somoni',
      'TMT': 'Turkmenistan-Manat',
      'TND': 'Tunesischer Dinar',
      'TOP': 'Tongaischer Pa’anga',
      'TRY': 'Türkische Lira',
      'TTD': 'Trinidad-und-Tobago-Dollar',
      'TWD': 'Neuer Taiwan-Dollar',
      'TZS': 'Tansania-Schilling',
      'UAH': 'Ukrainische Hrywnja',
      'UGX': 'Uganda-Schilling',
      'USD': 'US-Dollar',
      'UYU': 'Uruguayischer Peso',
      'UZS': 'Usbekistan-Sum',
      'VED': 'Bolívar Soberano',
      'VES': 'Venezolanischer Bolívar',
      'VND': 'Vietnamesischer Dong',
      'VUV': 'Vanuatu-Vatu',
      'WST': 'Samoanischer Tala',
      'XAF': 'CFA-Franc (BEAC)',
      'XCD': 'Ostkaribischer Dollar',
      'XCG': 'Karibischer Gulden',
      'XOF': 'CFA-Franc (BCEAO)',
      'XPF': 'CFP-Franc',
      'YER': 'Jemen-Rial',
      'ZAR': 'Südafrikanischer Rand',
      'ZMW': 'Kwacha',
      'ZWG': 'Simbabwe-Gold',
      'other': '$code',
    });
    return '$_temp0';
  }

  @override
  String get signOut => 'Abmelden';

  @override
  String get signOutFailed =>
      'Das hat nicht geklappt. Erlaube FairNex, auf diesem Gerät Daten zu speichern, und versuch es noch einmal.';

  @override
  String get startProblemSignOut =>
      'Wenn das nicht hilft, kannst du dich abmelden. Deine Daten werden dann von diesem Gerät gelöscht. Änderungen, die noch nicht gesendet wurden, gehen verloren. Alles andere bleibt in deinem Konto.';

  @override
  String get dataInUseTitle => 'Schließe die anderen FairNex-Tabs';

  @override
  String get dataInUseText =>
      'Sobald sie geschlossen sind, werden deine Daten aus diesem Browser gelöscht.';

  @override
  String get dataNotDeletedTitle => 'Deine Daten sind noch auf diesem Gerät';

  @override
  String get dataNotDeletedText =>
      'FairNex konnte sie noch nicht löschen und versucht es weiter. Wenn diese Meldung bleibt, schließe FairNex und öffne es noch einmal.';

  @override
  String get othersSignedInTitle => 'Deine anderen Geräte sind noch angemeldet';

  @override
  String get othersSignedInText =>
      'Der Server hat die Abmeldung nicht bestätigt. Melde dich wieder an und wähle noch einmal „Auf allen Geräten abmelden“.';

  @override
  String get profileSetupTitle => 'Richte dein Profil ein';

  @override
  String get profileSetupText =>
      'So sehen dich deine Freunde. Du kannst es später unter „Konto“ ändern.';

  @override
  String get profileLoading => 'Dein Profil wird geladen';

  @override
  String get profileOfflineTitle =>
      'FairNex braucht einmal Internet, um dein Profil zu laden';

  @override
  String get profileOfflineText =>
      'Danach läuft es weiter, auch wenn die Verbindung abbricht.';

  @override
  String get serverBusy => 'Der Server ist gerade ausgelastet';

  @override
  String get serverBusyText => 'FairNex versucht es von selbst noch einmal.';

  @override
  String get profileSignInAgainTitle =>
      'Melde dich noch einmal an, um dein Profil zu laden';

  @override
  String get signInAgain => 'Noch einmal anmelden';

  @override
  String get notNow => 'Nicht jetzt';

  @override
  String get accountDisabledTitle => 'Dieses Konto ist gesperrt';

  @override
  String get accountDisabledText =>
      'Du kannst dich abmelden und mit einer anderen Adresse anmelden.';

  @override
  String get tryAgain => 'Noch einmal versuchen';

  @override
  String get tryAgainToSync => 'Noch einmal versuchen zu synchronisieren';

  @override
  String get tryAgainToSave =>
      'Noch einmal versuchen, die Änderung zu speichern';

  @override
  String get tryingAgain => 'Es wird noch einmal versucht';

  @override
  String get nameLabel => 'Vor- und Nachname';

  @override
  String get nameEmpty => 'Gib deinen Namen ein.';

  @override
  String nameTooLong(int max) {
    return 'Dein Name darf höchstens $max Zeichen lang sein.';
  }

  @override
  String get emailHelp =>
      'Mit dieser Adresse meldest du dich an. Deine Freunde sehen sie nicht.';

  @override
  String get defaultCurrency => 'Standard­währung';

  @override
  String get chooseCurrency => 'Währung wählen';

  @override
  String get currencyMissing => 'Wähle die Währung, die du am meisten benutzt.';

  @override
  String get searchCurrency => 'Nach Name oder Kürzel suchen';

  @override
  String get currencyNotFound => 'Keine Währung gefunden.';

  @override
  String get language => 'Sprache';

  @override
  String get continueButton => 'Weiter';

  @override
  String get save => 'Speichern';

  @override
  String get saving => 'Wird gespeichert';

  @override
  String get saveFailed =>
      'Das hat nicht geklappt. FairNex konnte es auf diesem Gerät nicht speichern. Versuch es noch einmal.';

  @override
  String get editProfile => 'Profil bearbeiten';

  @override
  String get preferences => 'Einstellungen';

  @override
  String get yourData => 'Deine Daten';

  @override
  String get licences => 'Open-Source-Lizenzen';

  @override
  String get licencesLoading => 'Die Lizenzen werden geladen';

  @override
  String get licencesFailed =>
      'Die Lizenzen konnten nicht geladen werden. Prüfe dein Internet und versuch es noch einmal.';

  @override
  String appInfo(String version) {
    return 'FairNex $version · Open Source (AGPL-3.0)';
  }

  @override
  String get syncUpToDate => 'Alles synchroni­siert';

  @override
  String get syncRunning => 'Wird synchroni­siert …';

  @override
  String get syncOffline => 'Offline';

  @override
  String get syncOfflineText =>
      'FairNex läuft weiter und synchroni­siert, sobald die Verbindung wieder da ist.';

  @override
  String syncWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen warten auf diesem Gerät.',
      one: '1 Änderung wartet auf diesem Gerät.',
    );
    return '$_temp0';
  }

  @override
  String get syncSignInAgain =>
      'Melde dich noch einmal an, um zu synchroni­sieren';

  @override
  String get syncSignInAgainText =>
      'Bis dahin wird nichts gesendet oder geladen.';

  @override
  String get syncDisabledText =>
      'Es wird nichts mehr gesendet oder geladen. Was auf diesem Gerät ist, siehst du weiterhin.';

  @override
  String syncRejected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen sind für die anderen nicht gespeichert',
      one: '1 Änderung ist für die anderen nicht gespeichert',
    );
    return '$_temp0';
  }

  @override
  String get syncRejectedProfile =>
      'Der Server hat die Änderung an deinem Profil nicht angenommen.';

  @override
  String get discard => 'Verwerfen';

  @override
  String get lastSyncNow => 'Zuletzt synchroni­siert: gerade eben';

  @override
  String lastSyncMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zuletzt vor $count Minuten synchroni­siert',
      one: 'Zuletzt vor 1 Minute synchroni­siert',
    );
    return '$_temp0';
  }

  @override
  String lastSyncHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zuletzt vor $count Stunden synchroni­siert',
      one: 'Zuletzt vor 1 Stunde synchroni­siert',
    );
    return '$_temp0';
  }

  @override
  String lastSyncDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zuletzt vor $count Tagen synchroni­siert',
      one: 'Zuletzt vor 1 Tag synchroni­siert',
    );
    return '$_temp0';
  }

  @override
  String get signOutEverywhere => 'Auf allen Geräten abmelden';

  @override
  String get signOutTitle => 'Abmelden?';

  @override
  String get signOutEverywhereTitle => 'Auf allen Geräten abmelden?';

  @override
  String get signOutText =>
      'Die Daten auf diesem Gerät werden dann gelöscht. In deinem Konto bleiben sie.';

  @override
  String get signOutEverywhereText =>
      'Deine anderen Geräte zeigen dann die Anmeldeseite, spätestens etwa eine Stunde, nachdem sie online sind. Was dort gespeichert ist, wird nicht gelöscht. Ein Gerät, auf dem du dich schon neu anmelden sollst, zeigt deine Daten weiter.';

  @override
  String signOutWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen sind noch nicht in deinem Konto.',
      one: '1 Änderung ist noch nicht in deinem Konto.',
    );
    return '$_temp0';
  }

  @override
  String signOutRejected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Der Server hat $count Änderungen nicht angenommen.',
      one: 'Der Server hat 1 Änderung nicht angenommen.',
    );
    return '$_temp0';
  }

  @override
  String get signOutLoses =>
      'Wenn du dich jetzt abmeldest, geht das verloren. Alles andere bleibt in deinem Konto.';

  @override
  String get signOutUncounted =>
      'FairNex kann nicht feststellen, ob alle deine Änderungen schon in deinem Konto sind. Wenn du dich jetzt abmeldest, gehen Änderungen verloren, die dort noch fehlen.';

  @override
  String get staySignedIn => 'Angemeldet bleiben';

  @override
  String get signOutAnyway => 'Trotzdem abmelden';

  @override
  String get signOutSending => 'Deine letzten Änderungen werden gesendet';

  @override
  String get signingOut => 'Du wirst abgemeldet';
}
