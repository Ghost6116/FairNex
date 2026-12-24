/// What this device still has of somebody who has signed out. It should be [none].
enum LeftoverData {
  /// Everything is deleted, or the first try is still going on.
  none,

  /// Something still uses the data, most likely another tab of the browser. It is deleted soon after that
  /// one is closed.
  inUse,

  /// The device could not delete it.
  notDeleted,
}
