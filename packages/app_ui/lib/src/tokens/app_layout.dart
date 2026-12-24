import 'package:flutter/widgets.dart';

/// Spacing tokens in logical pixels, from `docs/design/tokens.json`.
abstract final class AppSpacing {
  /// Every allowed gap. Use one of these when no named value below fits.
  static const List<double> scale = [
    2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 40, 48, 56, 64, //
  ];

  /// Space at the edges of a phone screen.
  static const double screenPaddingMobile = 16;

  /// Space at the edges of a form on a phone.
  static const double formPaddingMobile = 24;

  /// Space around the page content on wide screens.
  static const double contentPaddingWeb = 32;

  /// Space inside a card.
  static const double cardPadding = 16;

  /// Space inside a large card.
  static const double cardPaddingLarge = 24;

  /// Gap between the cards of a list.
  static const double listGap = 16;

  /// Gap between the sections of a page.
  static const double sectionGap = 24;
}

/// Corner radius tokens in logical pixels, from `docs/design/tokens.json`.
abstract final class AppRadii {
  /// Badges: fully round.
  static const double badge = 999;

  /// Chips.
  static const double chip = 18;

  /// Buttons of normal height.
  static const double buttonLarge = 14;

  /// Small buttons.
  static const double buttonSmall = 10;

  /// Text fields.
  static const double field = 14;

  /// The highlight of a selected list row.
  static const double listSelection = 14;

  /// Cards.
  static const double card = 20;

  /// The large card at the top of a screen.
  static const double cardHero = 24;

  /// Dialogs.
  static const double dialog = 24;

  /// The sign-in card.
  static const double authCard = 28;

  /// Group avatars.
  static const double groupAvatar = 12;

  /// Icon buttons.
  static const double iconButton = 20;

  /// The floating action button.
  static const double fab = 20;

  /// The highlight behind the selected tab icon.
  static const double bottomNavIndicator = 16;

  /// Rows of the side panel.
  static const double sideNavItem = 12;

  /// Table rows.
  static const double tableRow = 10;
}

/// Size tokens in logical pixels, from `docs/design/tokens.json`.
abstract final class AppSizes {
  /// Height of a normal button.
  static const double buttonLarge = 48;

  /// Height of a small button.
  static const double buttonSmall = 36;

  /// Height of a chip.
  static const double chip = 36;

  /// Height of the box of a text field.
  static const double fieldBox = 52;

  /// Height of a list row.
  static const double listRow = 64;

  /// Height of a settings row.
  static const double settingsRow = 52;

  /// Height of the app bar.
  static const double appBar = 56;

  /// Height of the bottom navigation bar, without the safe area.
  ///
  /// The design draws 84 with the safe area of an iPhone. Flutter adds the safe area itself, and what
  /// is left of 84 would be too low for icon and label (`docs/DESIGN.md` section 4).
  static const double bottomNav = 64;

  /// Width of the side panel.
  static const double sideNav = 264;

  /// Width and height of the floating action button.
  static const double fab = 60;

  /// Width and height of an icon button.
  static const double iconButton = 40;

  /// Icons.
  static const double icon = 24;

  /// Small icons.
  static const double iconSmall = 20;

  /// Avatars in lists.
  static const double avatar = 40;

  /// Small avatars.
  static const double avatarSmall = 32;

  /// The avatar on a profile.
  static const double avatarProfile = 72;

  /// The avatar on a profile on wide screens.
  static const double avatarProfileLarge = 96;

  /// Font size of avatar initials, as a part of the avatar's width.
  static const double initialsToAvatarRatio = 0.375;
}

/// Whether the person has made all text so large that things next to each other need the whole width.
bool hasLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) >= 1.5;

/// Window widths at which the layout changes, from `docs/design/tokens.json`.
abstract final class AppBreakpoints {
  /// From here a rail at the side replaces the bottom bar.
  static const double medium = 600;

  /// From here the side panel replaces the rail.
  static const double expanded = 1200;
}
