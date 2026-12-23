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
  String get signInUnknownProblem =>
      'Etwas ist schiefgelaufen. Versuch es gleich noch einmal.';
}
