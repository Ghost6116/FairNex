/// The path of every screen.
abstract final class AppRoutes {
  static const String groups = '/groups';
  static const String friends = '/friends';
  static const String activity = '/activity';
  static const String account = '/account';

  /// The form for the own name and currency.
  static const String editProfile = '$account/profile';

  /// The licences of the free software in the app.
  static const String licences = '$account/licences';

  /// The first page of every tab, in the order of the navigation.
  static const List<String> tabs = [groups, friends, activity, account];

  /// The first page for somebody who is not signed in.
  static const String welcome = '/welcome';

  /// Sign-in, step 1: the email address.
  static const String welcomeEmail = '$welcome/email';

  /// Sign-in, step 2: the code from the mail.
  static const String welcomeCode = '$welcome/code';

  /// Asks somebody who is new for a name and a currency.
  static const String profileSetup = '/profile-setup';
}
