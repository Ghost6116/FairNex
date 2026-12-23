import 'package:flutter/widgets.dart';

/// The icons of the FairNex apps, named by what they mean. They come from the Lucide font in
/// `lib/assets/fonts/`.
///
/// Every icon must be a `static const` made with the constructor of [IconData] itself. Only then can a
/// release build leave the unused icons out of the font, which has more than 2,000.
/// `test/app_icons_test.dart` reads the Lucide name in each comment and checks the number behind it.
@staticIconProvider
abstract final class AppIcons {
  static const String _family = 'Lucide';
  static const String _package = 'app_ui';

  /// The Groups tab, and a group of the type "other". Lucide `users`.
  static const IconData groups = IconData(
    0xe1a4,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// The Friends tab. Lucide `user`.
  static const IconData friends = IconData(
    0xe19f,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// The Activity tab. Lucide `activity`.
  static const IconData activity = IconData(
    0xe038,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// The Account tab. Lucide `sliders-vertical`.
  static const IconData account = IconData(
    0xe162,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Search. Lucide `search`.
  static const IconData search = IconData(
    0xe151,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Reports. Lucide `chart-column`.
  static const IconData reports = IconData(
    0xe2a3,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Back to the page before. Lucide `chevron-left`.
  static const IconData back = IconData(
    0xe06e,
    fontFamily: _family,
    fontPackage: _package,
    matchTextDirection: true,
  );

  /// Points from one thing to the next, for example from the payer to the receiver. Lucide
  /// `arrow-right`.
  static const IconData forward = IconData(
    0xe049,
    fontFamily: _family,
    fontPackage: _package,
    matchTextDirection: true,
  );

  /// A row that opens a page. Lucide `chevron-right`.
  static const IconData chevronRight = IconData(
    0xe06f,
    fontFamily: _family,
    fontPackage: _package,
    matchTextDirection: true,
  );

  /// A field that opens a list. Lucide `chevron-down`.
  static const IconData chevronDown = IconData(
    0xe06d,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Closes a page or dialog, and empties a search field. Lucide `x`.
  static const IconData close = IconData(
    0xe1b2,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Done, chosen or synced. Lucide `check`.
  static const IconData check = IconData(
    0xe06c,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// More actions. Lucide `ellipsis`.
  static const IconData more = IconData(
    0xe0b6,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Adds an expense or a group. Lucide `plus`.
  static const IconData add = IconData(
    0xe13d,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Adds a friend or a member. Lucide `user-plus`.
  static const IconData addPerson = IconData(
    0xe1a2,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Edits something, and notes. Lucide `pen-line`.
  static const IconData edit = IconData(
    0xe130,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Deletes something. Lucide `trash`.
  static const IconData trash = IconData(
    0xe18d,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Copies text. Lucide `copy`.
  static const IconData copy = IconData(
    0xe09e,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Links, for example an invite. Lucide `link`.
  static const IconData link = IconData(
    0xe102,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Shows a QR code. Lucide `qr-code`.
  static const IconData qrCode = IconData(
    0xe1df,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Exports or downloads. Lucide `download`.
  static const IconData download = IconData(
    0xe0b2,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Filters a list. Lucide `funnel`.
  static const IconData filter = IconData(
    0xe0dc,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Sends a comment. Lucide `send`.
  static const IconData send = IconData(
    0xe152,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Signs out. Lucide `log-out`.
  static const IconData logout = IconData(
    0xe10e,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Email. Lucide `mail`.
  static const IconData mail = IconData(
    0xe10f,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Takes or chooses a photo. Lucide `camera`.
  static const IconData camera = IconData(
    0xe064,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// A receipt, and an expense without a category. Lucide `file-text`.
  static const IconData receipt = IconData(
    0xe0cc,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// A date. Lucide `calendar`.
  static const IconData calendar = IconData(
    0xe063,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// A comment. Lucide `message-circle`.
  static const IconData comment = IconData(
    0xe116,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Notifications and reminders. Lucide `bell`.
  static const IconData bell = IconData(
    0xe059,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// The language. Lucide `globe`.
  static const IconData globe = IconData(
    0xe0e8,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Cash and currencies. Lucide `wallet`.
  static const IconData wallet = IconData(
    0xe204,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Dark mode. Lucide `moon`.
  static const IconData moon = IconData(
    0xe11e,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Privacy and security. Lucide `shield`.
  static const IconData shield = IconData(
    0xe158,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Bank transfers, simplified debts and expenses that repeat. Lucide `repeat`.
  static const IconData repeat = IconData(
    0xe146,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Sync is running, or try again. Lucide `refresh-cw`.
  static const IconData sync = IconData(
    0xe145,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// No connection. Lucide `cloud-off`.
  static const IconData offline = IconData(
    0xe08d,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Something needs attention. Lucide `triangle-alert`.
  static const IconData warning = IconData(
    0xe193,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// A hint. Lucide `info`.
  static const IconData info = IconData(
    0xe0f9,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// A home: group type, and the category for rent and bills. Lucide `house`.
  static const IconData home = IconData(
    0xe0f5,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// A trip: group type. Lucide `map-pin`.
  static const IconData trip = IconData(
    0xe111,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// A couple: group type. Lucide `heart`.
  static const IconData couple = IconData(
    0xe0f2,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Category: food and drinks. Lucide `utensils`.
  static const IconData food = IconData(
    0xe2f6,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Category: groceries. Lucide `shopping-cart`.
  static const IconData groceries = IconData(
    0xe15c,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Category: transport. Lucide `car`.
  static const IconData transport = IconData(
    0xe1d5,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Category: fun. Lucide `zap`.
  static const IconData fun = IconData(
    0xe1b4,
    fontFamily: _family,
    fontPackage: _package,
  );

  /// Category: hotels and other places to sleep. Lucide `bed`.
  static const IconData lodging = IconData(
    0xe2c1,
    fontFamily: _family,
    fontPackage: _package,
  );
}
