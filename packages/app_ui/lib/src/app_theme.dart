import 'package:app_ui/src/app_icons.dart';
import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:app_ui/src/tokens/app_typography.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// The FairNex themes, built from the design tokens (`docs/DESIGN.md`).
abstract final class AppTheme {
  /// Light theme.
  static final ThemeData light = _build(Brightness.light, AppColors.light);

  /// Dark theme.
  static final ThemeData dark = _build(Brightness.dark, AppColors.dark);

  static ThemeData _build(Brightness brightness, AppColors colors) => ThemeData(
    colorScheme: _colorScheme(brightness, colors),
    extensions: [colors],
    scaffoldBackgroundColor: colors.canvas,
    fontFamily: AppTypography.fontFamily,
    package: AppTypography.fontPackage,
    textTheme: AppTypography.textTheme,
    // Without these two, buttons are 8 px lower in browsers on Windows, macOS and Linux.
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (context) => _actionIcon(
        AppIcons.back,
        MaterialLocalizations.of(context).backButtonTooltip,
      ),
      closeButtonIconBuilder: (context) => _actionIcon(
        AppIcons.close,
        MaterialLocalizations.of(context).closeButtonTooltip,
      ),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: colors.canvas,
      scrolledUnderElevation: 0,
      toolbarHeight: AppSizes.appBar,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadii.card)),
        side: BorderSide(color: colors.borderSubtle),
      ),
    ),
    chipTheme: _chips(colors),
    dialogTheme: DialogThemeData(
      // Close to the shadow of the design, which is 24 px lower and 48 px soft.
      elevation: 24,
      barrierColor: colors.scrim,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.dialog)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: _largeButton(colors)),
    floatingActionButtonTheme: _fab(colors),
    iconButtonTheme: IconButtonThemeData(style: _button(colors)),
    inputDecorationTheme: _fields(colors),
    navigationBarTheme: _navigationBar(colors),
    navigationRailTheme: _navigationRail(colors),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: _largeButton(colors).copyWith(
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? null // the default
              : colors.textPrimary,
        ),
      ),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return null; // the default
        return states.contains(WidgetState.selected)
            ? colors.primary
            : colors.borderStrong;
      }),
    ),
    textButtonTheme: TextButtonThemeData(style: _button(colors)),
  );

  // Android wants the name on the icon too, not only in the tooltip. Material's own icons do the same.
  static Widget _actionIcon(IconData icon, String name) => Icon(
    icon,
    semanticLabel: defaultTargetPlatform == TargetPlatform.android
        ? name
        : null,
  );

  // Switches, icon buttons, dividers and button colours need no theme of their own: Material takes
  // them from these roles, and the result is what the design shows.
  static ColorScheme _colorScheme(Brightness brightness, AppColors colors) =>
      ColorScheme(
        brightness: brightness,
        primary: colors.primary,
        onPrimary: colors.onPrimary,
        primaryContainer: colors.primaryContainer,
        onPrimaryContainer: colors.onContainer,
        secondary: colors.primary,
        onSecondary: colors.onPrimary,
        secondaryContainer: colors.primaryContainer,
        onSecondaryContainer: colors.onContainer,
        tertiary: colors.primary,
        onTertiary: colors.onPrimary,
        tertiaryContainer: colors.primaryContainer,
        onTertiaryContainer: colors.onContainer,
        error: colors.negative,
        onError: colors.surface,
        errorContainer: colors.negativeContainer,
        onErrorContainer: colors.negative,
        // The other surface levels fall back to `surface`.
        surface: colors.surface,
        onSurface: colors.textPrimary,
        surfaceContainerHighest: colors.muted,
        onSurfaceVariant: colors.textSecondary,
        outline: colors.borderStrong,
        outlineVariant: colors.borderSubtle,
        scrim: colors.scrim,
        inverseSurface: colors.textPrimary,
        onInverseSurface: colors.canvas,
        inversePrimary: colors.primaryContainer,
        surfaceTint: Colors.transparent,
      );

  /// A ring shows which button has the focus of the keyboard. Material only tints the button, and that is
  /// hard to see. The gap makes the ring work around buttons of every colour.
  static ButtonStyle _button(AppColors colors) => ButtonStyle(
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          // 2 px wide, 2 px away from the button.
          ? BorderSide(color: colors.primary, width: 2, strokeAlign: 3)
          : null, // the default
    ),
  );

  // No button colours here: filled and tonal buttons share this style, but not their colours.
  static ButtonStyle _largeButton(AppColors colors) => _button(colors).copyWith(
    minimumSize: const WidgetStatePropertyAll(Size(64, AppSizes.buttonLarge)),
    iconSize: const WidgetStatePropertyAll(AppSizes.icon),
    shape: const WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.buttonLarge)),
      ),
    ),
  );

  static ChipThemeData _chips(AppColors colors) => ChipThemeData(
    color: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? colors.primaryContainer
          : colors.muted,
    ),
    checkmarkColor: colors.onContainer,
    labelStyle: AppTypography.caption.copyWith(
      color: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? colors.onContainer
            : colors.textPrimary,
      ),
    ),
    padding: _fill(AppSizes.chip, AppTypography.caption, horizontal: 8),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadii.chip)),
    ),
    side: BorderSide.none,
  );

  static FloatingActionButtonThemeData _fab(AppColors colors) =>
      FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.fab)),
        ),
        sizeConstraints: const BoxConstraints.tightFor(
          width: AppSizes.fab,
          height: AppSizes.fab,
        ),
      );

  static InputDecorationThemeData _fields(AppColors colors) {
    OutlineInputBorder border(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(AppRadii.field)),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecorationThemeData(
      filled: true,
      fillColor: colors.muted,
      contentPadding: _fill(
        AppSizes.fieldBox,
        AppTypography.body,
        horizontal: 16,
      ),
      hintStyle: AppTypography.body.copyWith(color: colors.textTertiary),
      border: border(colors.borderStrong),
      enabledBorder: border(colors.borderStrong),
      disabledBorder: border(colors.borderSubtle),
      focusedBorder: border(colors.primary, width: 2),
      errorBorder: border(colors.negative),
      focusedErrorBorder: border(colors.negative, width: 2),
    );
  }

  static NavigationBarThemeData _navigationBar(AppColors colors) =>
      NavigationBarThemeData(
        height: AppSizes.bottomNav,
        backgroundColor: colors.surface,
        indicatorColor: colors.primaryContainer,
        indicatorShape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(AppRadii.bottomNavIndicator),
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => _navigationIcon(
            colors,
            selected: states.contains(WidgetState.selected),
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => _navigationLabel(
            colors,
            selected: states.contains(WidgetState.selected),
          ),
        ),
      );

  static NavigationRailThemeData _navigationRail(AppColors colors) =>
      NavigationRailThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.primaryContainer,
        indicatorShape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(AppRadii.bottomNavIndicator),
          ),
        ),
        labelType: NavigationRailLabelType.all,
        selectedIconTheme: _navigationIcon(colors, selected: true),
        unselectedIconTheme: _navigationIcon(colors, selected: false),
        selectedLabelTextStyle: _navigationLabel(colors, selected: true),
        unselectedLabelTextStyle: _navigationLabel(colors, selected: false),
      );

  static IconThemeData _navigationIcon(
    AppColors colors, {
    required bool selected,
  }) => IconThemeData(
    size: AppSizes.icon,
    color: selected ? colors.onContainer : colors.textSecondary,
  );

  static TextStyle _navigationLabel(
    AppColors colors, {
    required bool selected,
  }) => AppTypography.label.copyWith(
    color: selected ? colors.onContainer : colors.textSecondary,
    fontWeight: selected ? FontWeight.w700 : null,
    // The bottom bar has room for one line. A long press shows the whole label.
    overflow: TextOverflow.ellipsis,
  );

  /// Vertical padding that makes one line of [text] exactly [height] high. Larger text still grows.
  static EdgeInsets _fill(
    double height,
    TextStyle text, {
    required double horizontal,
  }) => EdgeInsets.symmetric(
    horizontal: horizontal,
    vertical: (height - text.fontSize! * text.height!) / 2,
  );
}

/// Button styles that a theme cannot hold, because it has one size and one colour per button type.
abstract final class AppButtonStyles {
  /// A small button, 36 px high. Works for filled, tonal and outlined buttons.
  static ButtonStyle small(BuildContext context) => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(64, AppSizes.buttonSmall)),
    iconSize: const WidgetStatePropertyAll(AppSizes.iconSmall),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
    shape: const WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.buttonSmall)),
      ),
    ),
    // From the theme, not from AppTypography: Flutter cannot animate between the two kinds.
    textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.labelMedium),
  );

  /// The colours of a `FilledButton` that deletes something or cannot be undone. For a small one, use
  /// `AppButtonStyles.danger(context).merge(AppButtonStyles.small(context))`.
  static ButtonStyle danger(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FilledButton.styleFrom(
      backgroundColor: colors.error,
      foregroundColor: colors.onError,
    );
  }
}
