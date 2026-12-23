import 'dart:convert';
import 'dart:io';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Compares the code with the design file. When one of these fails, change Figma and tokens.json
/// first, then the code (docs/DESIGN.md, "Source of truth").
void main() {
  final tokens = _Json.read('../../docs/design/tokens.json');

  for (final (name, colors) in [
    ('light', AppColors.light),
    ('dark', AppColors.dark),
  ]) {
    test('$name colours match tokens.json', () {
      final design = tokens.child('color').child(name).values;

      expect({
        for (final MapEntry(:key, :value) in design.entries)
          key: _colorFrom(value),
      }, _byTokenName(colors));
      expect(design, hasLength(27));
    });
  }

  test('the colours of the logo match tokens.json', () {
    final logo = tokens.child('color').child('logo').values;

    expect(AppColors.logoMintStrong, _colorFrom(logo['logo/mint-strong']));
  });

  test('text styles match tokens.json', () {
    final typography = tokens.child('typography');
    final design = typography.child('styles');
    const styles = {
      'hero': AppTypography.hero,
      'display': AppTypography.display,
      'titleLarge': AppTypography.titleLarge,
      'titleMedium': AppTypography.titleMedium,
      'body': AppTypography.body,
      'bodyStrong': AppTypography.bodyStrong,
      'caption': AppTypography.caption,
      'label': AppTypography.label,
      'amountLarge': AppTypography.amountLarge,
      'amountMedium': AppTypography.amountMedium,
    };

    expect(AppTypography.fontFamily, typography.values['fontFamily']);
    expect(styles.keys, design.values.keys);
    for (final MapEntry(key: name, value: style) in styles.entries) {
      final expected = design.child(name);
      expect(style.fontSize, expected.number('size'), reason: name);
      expect(
        style.fontSize! * style.height!,
        moreOrLessEquals(expected.number('lineHeight')),
        reason: name,
      );
      expect(style.fontWeight!.value, expected.number('weight'), reason: name);
      expect(
        style.letterSpacing,
        expected.number('letterSpacing'),
        reason: name,
      );
    }
  });

  testWidgets('the package bundles the font files of tokens.json', (
    tester,
  ) async {
    final manifest = await tester.runAsync(
      () => rootBundle.loadString('FontManifest.json'),
    );
    final family = (jsonDecode(manifest!) as List)
        .cast<Map<String, Object?>>()
        .firstWhere((entry) => entry['family'] == AppTypography.fontFamily);
    final fonts = (family['fonts']! as List).cast<Map<String, Object?>>();

    expect({
      for (final font in fonts)
        '${font['weight']}': (font['asset']! as String).split('/').last,
    }, tokens.child('typography').child('fontFiles').values);
  });

  test('radii match tokens.json', () {
    expect(const {
      'badge': AppRadii.badge,
      'chip': AppRadii.chip,
      'buttonLarge': AppRadii.buttonLarge,
      'buttonSmall': AppRadii.buttonSmall,
      'field': AppRadii.field,
      'listSelection': AppRadii.listSelection,
      'card': AppRadii.card,
      'cardHero': AppRadii.cardHero,
      'dialog': AppRadii.dialog,
      'authCard': AppRadii.authCard,
      'groupAvatar': AppRadii.groupAvatar,
      'iconButton': AppRadii.iconButton,
      'fab': AppRadii.fab,
      'bottomNavIndicator': AppRadii.bottomNavIndicator,
      'sideNavItem': AppRadii.sideNavItem,
      'tableRow': AppRadii.tableRow,
    }, tokens.child('radius').values);
  });

  test('spacing matches tokens.json', () {
    expect(const {
      'scale': AppSpacing.scale,
      'screenPaddingMobile': AppSpacing.screenPaddingMobile,
      'formPaddingMobile': AppSpacing.formPaddingMobile,
      'contentPaddingWeb': AppSpacing.contentPaddingWeb,
      'cardPadding': AppSpacing.cardPadding,
      'cardPaddingLarge': AppSpacing.cardPaddingLarge,
      'listGap': AppSpacing.listGap,
      'sectionGap': AppSpacing.sectionGap,
    }, tokens.child('spacing').values);
  });

  test('sizes match tokens.json', () {
    expect(const {
      'buttonLarge': AppSizes.buttonLarge,
      'buttonSmall': AppSizes.buttonSmall,
      'chip': AppSizes.chip,
      'fieldBox': AppSizes.fieldBox,
      'listRow': AppSizes.listRow,
      'settingsRow': AppSizes.settingsRow,
      'appBar': AppSizes.appBar,
      // 84 in the design includes the safe area; AppSizes.bottomNav does not.
      'bottomNav': 84,
      'sideNav': AppSizes.sideNav,
      'fab': AppSizes.fab,
      'iconButton': AppSizes.iconButton,
      'icon': AppSizes.icon,
      'iconSmall': AppSizes.iconSmall,
      // Part of the icon drawings, so there is nothing to set in code.
      'iconStroke': 2,
      'avatar': {
        'default': AppSizes.avatar,
        'small': AppSizes.avatarSmall,
        'profile': AppSizes.avatarProfile,
        'profileLarge': AppSizes.avatarProfileLarge,
      },
      'initialsToAvatarRatio': AppSizes.initialsToAvatarRatio,
    }, tokens.child('size').values);
  });

  test('breakpoints match tokens.json', () {
    final design = tokens.child('layout').child('breakpoints');

    expect(AppBreakpoints.medium, design.child('medium').number('minWidth'));
    expect(
      AppBreakpoints.expanded,
      design.child('expanded').number('minWidth'),
    );
  });

  test('colours blend between light and dark while the theme changes', () {
    const light = AppColors.light;
    const dark = AppColors.dark;

    expect(_byTokenName(light.lerp(dark, 0)), _byTokenName(light));
    expect(_byTokenName(light.lerp(dark, 1)), _byTokenName(dark));
    expect(light.lerp(null, 0.5), same(light));
    expect(light.copyWith(), same(light));
  });
}

Map<String, Color> _byTokenName(AppColors colors) => {
  'brand/primary': colors.primary,
  'brand/primary-container': colors.primaryContainer,
  'brand/on-primary': colors.onPrimary,
  'brand/on-container': colors.onContainer,
  'bg/canvas': colors.canvas,
  'bg/surface': colors.surface,
  'bg/muted': colors.muted,
  'border/subtle': colors.borderSubtle,
  'border/strong': colors.borderStrong,
  'text/primary': colors.textPrimary,
  'text/secondary': colors.textSecondary,
  'text/tertiary': colors.textTertiary,
  'status/positive': colors.positive,
  'status/positive-bg': colors.positiveContainer,
  'status/negative': colors.negative,
  'status/negative-bg': colors.negativeContainer,
  for (final (i, name) in [
    'teal',
    'coral',
    'violet',
    'amber',
    'sky',
  ].indexed) ...{
    'avatar/$name-bg': colors.avatarTones[i].background,
    'avatar/$name-fg': colors.avatarTones[i].foreground,
  },
  'overlay/scrim': colors.scrim,
};

/// Reads `#RRGGBB`, or an object with `hex` and `alpha`.
Color _colorFrom(Object? token) {
  if (token is String) {
    return Color(0xFF000000 | int.parse(token.substring(1), radix: 16));
  }
  final json = _Json(token! as Map<String, Object?>);
  return _colorFrom(json.values['hex']).withValues(alpha: json.number('alpha'));
}

class _Json {
  const _Json(this.values);

  _Json.read(String path)
    : this(jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>);

  final Map<String, Object?> values;

  _Json child(String key) => _Json(values[key]! as Map<String, Object?>);

  double number(String key) => (values[key]! as num).toDouble();
}
