/// The path of every screen.
abstract final class AppRoutes {
  static const String groups = '/groups';
  static const String friends = '/friends';
  static const String activity = '/activity';
  static const String account = '/account';

  /// The first page of every tab, in the order of the navigation.
  static const List<String> tabs = [groups, friends, activity, account];
}
