import 'package:material_ui/material_ui.dart';

/// The text styles from `docs/design/tokens.json`, under their Figma names.
///
/// Most widgets get these through the theme's [TextTheme]. The names differ there: the Figma style
/// Title/Large is `headlineSmall`, and Title/Medium is `titleLarge`.
abstract final class AppTypography {
  /// The bundled font family.
  static const String fontFamily = 'Plus Jakarta Sans';

  /// The package that bundles [fontFamily].
  static const String fontPackage = 'app_ui';

  /// Web sign-in headline.
  static const TextStyle hero = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 52,
    height: 60 / 52,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.2,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Brand name on the welcome screens.
  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Screen and page titles.
  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 24,
    height: 32 / 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Section, card and app bar titles.
  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Default text.
  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Row titles and labels of normal buttons.
  static const TextStyle bodyStrong = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Subtitles, helper text and labels of small buttons.
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Tabs, badges and table headers.
  static const TextStyle label = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The main amount on a screen. All digits have the same width, so columns line up.
  static const TextStyle amountLarge = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 36,
    height: 44 / 36,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.8,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Amounts on cards. All digits have the same width, so columns line up.
  static const TextStyle amountMedium = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Amounts in lists: [bodyStrong], but all digits have the same width, so columns line up.
  static const TextStyle amountSmall = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// The styles under Material's names. The design names 11 of the 15 roles; `displayMedium`,
  /// `displaySmall`, `headlineMedium` and `titleMedium` use the nearest style.
  static const TextTheme textTheme = TextTheme(
    displayLarge: hero,
    displayMedium: display,
    displaySmall: display,
    headlineLarge: display,
    headlineMedium: titleLarge,
    headlineSmall: titleLarge,
    titleLarge: titleMedium,
    titleMedium: bodyStrong,
    titleSmall: bodyStrong,
    bodyLarge: body,
    bodyMedium: body,
    bodySmall: caption,
    labelLarge: bodyStrong,
    labelMedium: caption,
    labelSmall: label,
  );
}
