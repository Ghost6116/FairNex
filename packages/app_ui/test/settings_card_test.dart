import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';
import 'support/show.dart';

void main() {
  setUpAll(loadBundledFont);

  final tile = find.byType(SettingsTile);

  Widget currency({
    String label = 'Standardwährung',
    String value = 'EUR (€)',
    VoidCallback? onTap,
  }) => SettingsCard(
    title: 'Einstellungen',
    children: [
      SettingsTile(
        icon: AppIcons.wallet,
        label: label,
        value: value,
        onTap: onTap ?? () {},
      ),
    ],
  );

  testWidgets('a row looks like M12: icon box, name, value, arrow', (
    tester,
  ) async {
    await show(tester, currency());
    final card = tester.getRect(find.byType(Card));
    final box = tester.getRect(
      find.descendant(of: tile, matching: find.byType(Container)),
    );
    final label = tester.getRect(find.text('Standardwährung'));
    final value = tester.getRect(find.text('EUR (€)'));
    final arrow = tester.getRect(find.byIcon(AppIcons.chevronRight));

    expect(tester.getSize(tile).height, AppSizes.settingsRow);
    expect(box.size, const Size.square(36));
    expect(box.left - card.left, AppSpacing.cardPadding);
    expect(label.left - box.right, 14);
    expect(card.right - arrow.right, AppSpacing.cardPadding);
    expect(value.right, lessThan(arrow.left));
    expect(value.center.dy, moreOrLessEquals(label.center.dy, epsilon: 1));
  });

  testWidgets('a row without an icon starts with the name', (tester) async {
    await show(
      tester,
      SettingsCard(
        children: [SettingsTile(label: 'drift', onTap: () {})],
      ),
    );

    expect(
      tester.getRect(find.text('drift')).left -
          tester.getRect(find.byType(Card)).left,
      AppSpacing.cardPadding,
    );
    expect(tester.getSize(tile).height, AppSizes.settingsRow);
  });

  testWidgets('the title is above the card, and inside of it from 1200 px', (
    tester,
  ) async {
    for (final (width, isInside) in [(1199.0, false), (1200.0, true)]) {
      await show(tester, currency(), size: Size(width, 800));
      final title = tester.getRect(find.text('Einstellungen'));
      final card = tester.getRect(find.byType(Card));

      expect(card.contains(title.center), isInside, reason: '$width');
      expect(title.bottom, lessThan(tester.getRect(tile).top));
    }
  });

  testWidgets('a value without room moves below the name', (tester) async {
    const longValue = 'BAM · Bosnien-Herzegowina, konvertierbare Mark (KM)';
    for (final (value, textScale) in [(longValue, 1.0), ('EUR (€)', 2.0)]) {
      await show(
        tester,
        currency(value: value),
        size: const Size(320, 800),
        textScale: textScale,
      );

      expect(tester.takeException(), isNull);
      final label = tester.getRect(find.text('Standardwährung'));
      final below = tester.getRect(find.text(value));
      expect(below.top, greaterThanOrEqualTo(label.bottom), reason: value);
      expect(below.left, label.left);
      // It grows, nothing is cut off.
      expect(tester.getRect(tile).contains(below.bottomRight), isTrue);
    }
  });

  testWidgets('every row is a button of its own, the title a heading', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await show(
      tester,
      SettingsCard(
        title: 'Einstellungen',
        children: [
          SettingsTile(
            icon: AppIcons.globe,
            label: 'Sprache',
            value: 'Deutsch',
            onTap: () => taps++,
          ),
          SettingsTile(icon: AppIcons.logout, label: 'Abmelden', onTap: () {}),
        ],
      ),
    );

    expect(
      tester.getSemantics(find.text('Einstellungen')),
      isSemantics(label: 'Einstellungen', isHeader: true),
    );
    expect(
      tester.getSemantics(tile.first),
      isSemantics(
        label: 'Sprache\nDeutsch',
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(tile.last),
      isSemantics(label: 'Abmelden', isButton: true, hasTapAction: true),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('the keyboard focus is a ring inside the row', (tester) async {
    await show(tester, currency());
    expect(materialOf(tester, tile).shape, isA<RoundedRectangleBorder>());
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();

    final side = (materialOf(tester, tile).shape! as OutlinedBorder).side;
    expect(side.color, AppColors.light.primary);
    expect(side.width, 2);
    expect(side.strokeOutset, 0);
  });
}
