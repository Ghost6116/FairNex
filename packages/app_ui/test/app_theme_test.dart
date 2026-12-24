import 'package:app_ui/app_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';

const _bundledFont = 'packages/app_ui/Plus Jakarta Sans';

void main() {
  for (final (name, theme, colors) in [
    ('light', AppTheme.light, AppColors.light),
    ('dark', AppTheme.dark, AppColors.dark),
  ]) {
    group('$name theme', () {
      test('uses the exact design colours', () {
        final scheme = theme.colorScheme;

        expect(theme.brightness.name, name);
        expect(theme.extension<AppColors>(), same(colors));
        expect(theme.scaffoldBackgroundColor, colors.canvas);
        expect(scheme.primary, colors.primary);
        expect(scheme.onPrimary, colors.onPrimary);
        expect(scheme.primaryContainer, colors.primaryContainer);
        expect(scheme.onPrimaryContainer, colors.onContainer);
        expect(scheme.secondaryContainer, colors.primaryContainer);
        expect(scheme.onSecondaryContainer, colors.onContainer);
        expect(scheme.surface, colors.surface);
        expect(scheme.surfaceContainer, colors.surface);
        expect(scheme.surfaceContainerHighest, colors.muted);
        expect(scheme.outline, colors.borderStrong);
        expect(scheme.outlineVariant, colors.borderSubtle);
        expect(scheme.onSurface, colors.textPrimary);
        expect(scheme.onSurfaceVariant, colors.textSecondary);
        expect(scheme.error, colors.negative);
        expect(scheme.surfaceDim, colors.surface);
        expect(theme.dialogTheme.barrierColor, colors.scrim);
        // As "Cancel" in W05. The main button next to it has the colour.
        expect(
          theme.outlinedButtonTheme.style!.foregroundColor!.resolve({}),
          colors.textPrimary,
        );
        expect(theme.floatingActionButtonTheme.backgroundColor, colors.primary);
        expect(
          theme.floatingActionButtonTheme.foregroundColor,
          colors.onPrimary,
        );
        expect(theme.inputDecorationTheme.fillColor, colors.muted);
        expect(
          theme.inputDecorationTheme.hintStyle!.color,
          colors.textTertiary,
        );
      });

      test('uses the exact corner radii and outlines', () {
        const none = <WidgetState>{};
        RoundedRectangleBorder shape(double radius, {BorderSide? side}) =>
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius),
              side: side ?? BorderSide.none,
            );
        OutlineInputBorder outline(Color color, double width) =>
            OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.field),
              borderSide: BorderSide(color: color, width: width),
            );
        final button = shape(AppRadii.buttonLarge);
        final indicator = shape(AppRadii.bottomNavIndicator);
        final field = theme.inputDecorationTheme;

        expect(theme.filledButtonTheme.style!.shape!.resolve(none), button);
        expect(theme.outlinedButtonTheme.style!.shape!.resolve(none), button);
        expect(theme.chipTheme.shape, shape(AppRadii.chip));
        expect(theme.floatingActionButtonTheme.shape, shape(AppRadii.fab));
        expect(theme.navigationBarTheme.indicatorShape, indicator);
        expect(theme.navigationRailTheme.indicatorShape, indicator);
        expect(theme.dialogTheme.shape, shape(AppRadii.dialog));
        expect(
          theme.cardTheme.shape,
          shape(AppRadii.card, side: BorderSide(color: colors.borderSubtle)),
        );
        expect(theme.cardTheme.elevation, 0);
        expect(field.enabledBorder, outline(colors.borderStrong, 1));
        expect(field.focusedBorder, outline(colors.primary, 2));
        expect(field.errorBorder, outline(colors.negative, 1));
      });

      test('shows what is selected', () {
        const off = <WidgetState>{};
        const on = {WidgetState.selected};
        final bar = theme.navigationBarTheme;
        final rail = theme.navigationRailTheme;
        final radio = theme.radioTheme.fillColor!;
        final chip = theme.chipTheme.color!;

        expect(bar.indicatorColor, colors.primaryContainer);
        expect(bar.iconTheme!.resolve(on)!.color, colors.onContainer);
        expect(bar.iconTheme!.resolve(off)!.color, colors.textSecondary);
        expect(bar.labelTextStyle!.resolve(on)!.color, colors.onContainer);
        expect(bar.labelTextStyle!.resolve(off)!.color, colors.textSecondary);
        expect(rail.indicatorColor, colors.primaryContainer);
        expect(rail.selectedIconTheme!.color, colors.onContainer);
        expect(rail.unselectedIconTheme!.color, colors.textSecondary);
        expect(rail.selectedLabelTextStyle!.color, colors.onContainer);
        expect(rail.unselectedLabelTextStyle!.color, colors.textSecondary);
        expect(radio.resolve(on), colors.primary);
        expect(radio.resolve(off), colors.borderStrong);
        expect(chip.resolve(on), colors.primaryContainer);
        expect(chip.resolve(off), colors.muted);
      });

      testWidgets('the danger button is the warning colour', (tester) async {
        late ButtonStyle style;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (context) {
                style = AppButtonStyles.danger(context);
                return const SizedBox();
              },
            ),
          ),
        );

        expect(style.backgroundColor!.resolve({}), colors.negative);
        expect(style.foregroundColor!.resolve({}), colors.surface);
      });

      test('uses the bundled font for every text style', () {
        for (final textTheme in [theme.textTheme, theme.primaryTextTheme]) {
          for (final MapEntry(key: role, value: style) in _roles(
            textTheme,
          ).entries) {
            expect(style!.fontFamily, _bundledFont, reason: role);
          }
        }
      });

      test('gives every role the size and weight of its design style', () {
        final expected = _roles(AppTypography.textTheme);

        for (final MapEntry(key: role, value: style) in _roles(
          theme.textTheme,
        ).entries) {
          final design = expected[role]!;
          expect(style!.fontSize, design.fontSize, reason: role);
          expect(style.height, design.height, reason: role);
          expect(style.fontWeight, design.fontWeight, reason: role);
          expect(style.letterSpacing, design.letterSpacing, reason: role);
          expect(style.color, isNotNull, reason: role);
        }
      });
    });
  }

  // Android's screen reader wants the name on the icon, the others take it from the tooltip.
  for (final (platform, hasNameOnIcon) in [
    (TargetPlatform.android, true),
    (TargetPlatform.iOS, false),
  ]) {
    testWidgets('back and close show our icons on ${platform.name}', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Row(children: [BackButton(), CloseButton()]),
        ),
      );
      final back = tester.widget<Icon>(find.byIcon(AppIcons.back));
      final close = tester.widget<Icon>(find.byIcon(AppIcons.close));
      debugDefaultTargetPlatformOverride = null;

      expect(back.semanticLabel, hasNameOnIcon ? 'Back' : null);
      expect(close.semanticLabel, hasNameOnIcon ? 'Close' : null);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
    });
  }

  test('Material names map to the Figma styles of DESIGN.md section 3', () {
    const theme = AppTypography.textTheme;

    expect(theme.displayLarge, AppTypography.hero);
    expect(theme.headlineLarge, AppTypography.display);
    expect(theme.headlineSmall, AppTypography.titleLarge);
    expect(theme.titleLarge, AppTypography.titleMedium);
    expect(theme.bodyLarge, AppTypography.body);
    expect(theme.bodyMedium, AppTypography.body);
    expect(theme.labelLarge, AppTypography.bodyStrong);
    expect(theme.titleSmall, AppTypography.bodyStrong);
    expect(theme.bodySmall, AppTypography.caption);
    expect(theme.labelMedium, AppTypography.caption);
    expect(theme.labelSmall, AppTypography.label);
  });

  test('amounts in lists differ from Body/Strong only in their digits', () {
    expect(
      AppTypography.amountSmall,
      AppTypography.bodyStrong.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  });

  testWidgets('amounts of the same length are equally wide', (tester) async {
    await tester.runAsync(loadBundledFont);
    Future<double> widthOf(String amount, TextStyle style) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Center(child: Text(amount, style: style)),
        ),
      );
      return tester.getSize(find.text(amount)).width;
    }

    for (final style in [
      AppTypography.amountLarge,
      AppTypography.amountMedium,
      AppTypography.amountSmall,
    ]) {
      expect(await widthOf('111.11', style), await widthOf('888.88', style));
    }
  });
}

Map<String, TextStyle?> _roles(TextTheme theme) => {
  'displayLarge': theme.displayLarge,
  'displayMedium': theme.displayMedium,
  'displaySmall': theme.displaySmall,
  'headlineLarge': theme.headlineLarge,
  'headlineMedium': theme.headlineMedium,
  'headlineSmall': theme.headlineSmall,
  'titleLarge': theme.titleLarge,
  'titleMedium': theme.titleMedium,
  'titleSmall': theme.titleSmall,
  'bodyLarge': theme.bodyLarge,
  'bodyMedium': theme.bodyMedium,
  'bodySmall': theme.bodySmall,
  'labelLarge': theme.labelLarge,
  'labelMedium': theme.labelMedium,
  'labelSmall': theme.labelSmall,
};
