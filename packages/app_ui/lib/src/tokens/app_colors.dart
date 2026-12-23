import 'package:material_ui/material_ui.dart';

/// The background and text colour of one avatar.
@immutable
class AvatarTone {
  /// Creates a tone.
  const AvatarTone({required this.background, required this.foreground});

  /// Fill colour of the circle.
  final Color background;

  /// Colour of the initials or icon.
  final Color foreground;
}

/// Every colour token from `docs/design/tokens.json`, for one brightness.
///
/// Most widgets get these through the theme's `ColorScheme`. Read this class for the colours Material
/// has no role for, such as [positive] and [negative]: `AppColors.of(context).positive`.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors._({
    required this.primary,
    required this.primaryContainer,
    required this.onPrimary,
    required this.onContainer,
    required this.canvas,
    required this.surface,
    required this.muted,
    required this.borderSubtle,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.positive,
    required this.positiveContainer,
    required this.negative,
    required this.negativeContainer,
    required this.avatarTones,
    required this.scrim,
  });

  /// The colours of the nearest theme.
  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  /// Light colours.
  static const AppColors light = AppColors._(
    primary: Color(0xFF0F766E),
    primaryContainer: Color(0xFFCCFBF1),
    onPrimary: Color(0xFFFFFFFF),
    onContainer: Color(0xFF115E59),
    canvas: Color(0xFFF6F7F4),
    surface: Color(0xFFFFFFFF),
    muted: Color(0xFFEEF2EF),
    borderSubtle: Color(0xFFE3E8E5),
    borderStrong: Color(0xFF808D88),
    textPrimary: Color(0xFF101816),
    textSecondary: Color(0xFF4E5B56),
    textTertiary: Color(0xFF63706B),
    positive: Color(0xFF15803D),
    positiveContainer: Color(0xFFDCFCE7),
    negative: Color(0xFFC2410C),
    negativeContainer: Color(0xFFFFEDD5),
    avatarTones: [
      AvatarTone(background: Color(0xFFCCFBF1), foreground: Color(0xFF0F766E)),
      AvatarTone(background: Color(0xFFFFE4E6), foreground: Color(0xFFBE123C)),
      AvatarTone(background: Color(0xFFEDE9FE), foreground: Color(0xFF6D28D9)),
      AvatarTone(background: Color(0xFFFEF3C7), foreground: Color(0xFFB45309)),
      AvatarTone(background: Color(0xFFE0F2FE), foreground: Color(0xFF0369A1)),
    ],
    scrim: Color.from(
      alpha: 0.48,
      red: 16 / 255,
      green: 24 / 255,
      blue: 22 / 255,
    ),
  );

  /// Dark colours.
  static const AppColors dark = AppColors._(
    primary: Color(0xFF2DD4BF),
    primaryContainer: Color(0xFF123F3B),
    onPrimary: Color(0xFF042F2E),
    onContainer: Color(0xFF99F6E4),
    canvas: Color(0xFF0B0F0E),
    surface: Color(0xFF141A19),
    muted: Color(0xFF1E2725),
    borderSubtle: Color(0xFF2B3532),
    borderStrong: Color(0xFF6F7C77),
    textPrimary: Color(0xFFEEF3F1),
    textSecondary: Color(0xFF9DAAA5),
    textTertiary: Color(0xFF87948F),
    positive: Color(0xFF4ADE80),
    positiveContainer: Color(0xFF123222),
    negative: Color(0xFFFB923C),
    negativeContainer: Color(0xFF3A2010),
    avatarTones: [
      AvatarTone(background: Color(0xFF123F3B), foreground: Color(0xFF99F6E4)),
      AvatarTone(background: Color(0xFF4C1D24), foreground: Color(0xFFFDA4AF)),
      AvatarTone(background: Color(0xFF2E1F5E), foreground: Color(0xFFC4B5FD)),
      AvatarTone(background: Color(0xFF422F0A), foreground: Color(0xFFFCD34D)),
      AvatarTone(background: Color(0xFF0C2D48), foreground: Color(0xFF7DD3FC)),
    ],
    scrim: Color.from(alpha: 0.64, red: 0, green: 0, blue: 0),
  );

  /// Token `logo/mint-strong`: the lower half of the logo on white. The same in light and dark mode.
  static const Color logoMintStrong = Color(0xFF14B8A6);

  /// Token `brand/primary`: main buttons, links and selected items.
  final Color primary;

  /// Token `brand/primary-container`: tonal buttons, selected chips, the tab highlight.
  final Color primaryContainer;

  /// Token `brand/on-primary`: text on [primary].
  final Color onPrimary;

  /// Token `brand/on-container`: text on [primaryContainer].
  final Color onContainer;

  /// Token `bg/canvas`: the page background.
  final Color canvas;

  /// Token `bg/surface`: cards, sheets, dialogs and navigation.
  final Color surface;

  /// Token `bg/muted`: fields, chips and icon bubbles. Never put [positive] text on it: in light mode
  /// that pair has too little contrast.
  final Color muted;

  /// Token `border/subtle`: card edges and dividers. Decoration only.
  final Color borderSubtle;

  /// Token `border/strong`: outlines of fields, buttons and radios.
  final Color borderStrong;

  /// Token `text/primary`.
  final Color textPrimary;

  /// Token `text/secondary`.
  final Color textSecondary;

  /// Token `text/tertiary`: dates, hints and captions. The lightest text colour allowed.
  final Color textTertiary;

  /// Token `status/positive`: "owes you". Always next to a text note.
  final Color positive;

  /// Token `status/positive-bg`.
  final Color positiveContainer;

  /// Token `status/negative`: "you owe", and errors. Always next to a text note.
  final Color negative;

  /// Token `status/negative-bg`.
  final Color negativeContainer;

  /// Tokens `avatar/*`, in the order teal, coral, violet, amber, sky.
  final List<AvatarTone> avatarTones;

  /// Token `overlay/scrim`: the see-through layer behind dialogs.
  final Color scrim;

  /// Returns this object: the colours are fixed tokens, so there is nothing to change.
  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors._(
      primary: mix(primary, other.primary),
      primaryContainer: mix(primaryContainer, other.primaryContainer),
      onPrimary: mix(onPrimary, other.onPrimary),
      onContainer: mix(onContainer, other.onContainer),
      canvas: mix(canvas, other.canvas),
      surface: mix(surface, other.surface),
      muted: mix(muted, other.muted),
      borderSubtle: mix(borderSubtle, other.borderSubtle),
      borderStrong: mix(borderStrong, other.borderStrong),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      textTertiary: mix(textTertiary, other.textTertiary),
      positive: mix(positive, other.positive),
      positiveContainer: mix(positiveContainer, other.positiveContainer),
      negative: mix(negative, other.negative),
      negativeContainer: mix(negativeContainer, other.negativeContainer),
      avatarTones: [
        for (final (i, tone) in avatarTones.indexed)
          AvatarTone(
            background: mix(tone.background, other.avatarTones[i].background),
            foreground: mix(tone.foreground, other.avatarTones[i].foreground),
          ),
      ],
      scrim: mix(scrim, other.scrim),
    );
  }
}
