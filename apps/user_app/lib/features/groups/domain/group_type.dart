/// What a group is for. The database stores these names.
enum GroupType {
  trip,
  home,
  couple,
  other,

  /// The hidden group of two friends. Only the server makes one.
  direct,
}
