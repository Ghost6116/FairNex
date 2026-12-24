import 'package:app_ui/app_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/bundled_font.dart';
import 'support/show.dart';

void main() {
  setUpAll(loadBundledFont);

  final avatar = find.byType(PersonAvatar);
  final letters = find.descendant(of: avatar, matching: find.byType(Text));

  Color? backgroundOf(WidgetTester tester) {
    final circle = tester.widget<Container>(
      find.descendant(of: avatar, matching: find.byType(Container)),
    );
    return (circle.decoration! as BoxDecoration).color;
  }

  for (final (name, initials) in [
    ('Lena Bauer', 'LB'),
    ('lena bauer', 'LB'),
    ('Lena', 'L'),
    ('  Lena   Bauer ', 'LB'),
    // The first and the last word, whatever stands between them.
    ('Mia van der Berg', 'MB'),
    ('émile Zola', 'ÉZ'),
    // The accent is a character of its own here.
    ('e\u0301mile Zola', 'E\u0301Z'),
    ('Anna (Berlin)', 'AB'),
    ('Lena 🎉', 'L'),
    ('🎉 Lena Bauer', 'LB'),
    ('Player 1', 'P1'),
    // One picture made of several characters.
    ('👩‍👩‍👧 🎉', '👩‍👩‍👧'),
    ('🇩🇪', '🇩🇪'),
    ('محمد علي', 'مع'),
    ('李小龙', '李'),
    ('नेहा शर्मा', 'नेश'),
  ]) {
    testWidgets('"$name" becomes "$initials"', (tester) async {
      await show(tester, PersonAvatar(id: 'a', name: name));

      expect(tester.widget<Text>(letters).data, initials);
    });
  }

  for (final name in ['', '  ']) {
    testWidgets('without a name ("$name") there is an icon', (tester) async {
      await show(tester, PersonAvatar(id: 'a', name: name));

      expect(letters, findsNothing);
      expect(find.byIcon(AppIcons.friends), findsOneWidget);
    });
  }

  // Fixed on purpose: with another formula, everybody would get another colour with an update.
  for (final (id, tone) in [
    ('3f2b8c1e-9a4d-4e6f-8b1a-2c3d4e5f6a7b', 3),
    ('00000000-0000-4000-8000-000000000000', 3),
    ('00000000-0000-4000-8000-000000000001', 4),
    ('7c9e6679-7425-40de-944b-e07fc1f90ae7', 1),
  ]) {
    testWidgets('$id always has colour $tone', (tester) async {
      for (final (theme, colors) in [
        (AppTheme.light, AppColors.light),
        (AppTheme.dark, AppColors.dark),
      ]) {
        await show(
          tester,
          PersonAvatar(id: id, name: 'Lena'),
          theme: theme,
        );

        expect(backgroundOf(tester), colors.avatarTones[tone].background);
        expect(
          tester.widget<Text>(letters).style!.color,
          colors.avatarTones[tone].foreground,
        );
      }
    });
  }

  testWidgets('the letters stay in the circle, also with large text', (
    tester,
  ) async {
    for (final size in [24.0, AppSizes.avatar, 96.0]) {
      await show(
        tester,
        Align(
          child: PersonAvatar(id: 'a', name: 'Wim Wwwwww', size: size),
        ),
        textScale: 2,
      );

      expect(tester.getSize(avatar), Size.square(size));
      final text = tester.getRect(letters);
      final center = tester.getCenter(avatar);
      for (final corner in [text.centerLeft, text.centerRight]) {
        expect((corner - center).distance, lessThan(size / 2));
      }
    }
  });

  testWidgets('screen readers skip the letters', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, const PersonAvatar(id: 'a', name: 'Lena Bauer'));

    expect(find.semantics.byLabel('LB'), findsNothing);
    handle.dispose();
  });

  group('PersonCard', () {
    testWidgets('is one button with name and detail', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await show(
        tester,
        PersonCard(
          id: 'a',
          name: 'Lena Bauer',
          detail: 'lena@example.com',
          onTap: () => taps++,
        ),
      );
      final card = find.byType(PersonCard);

      expect(
        tester.getSemantics(card),
        isSemantics(
          label: 'Lena Bauer\nlena@example.com',
          isButton: true,
          isFocusable: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(card);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(taps, 2);
      handle.dispose();
    });

    testWidgets('needs no detail', (tester) async {
      final handle = tester.ensureSemantics();
      await show(tester, PersonCard(id: 'a', name: 'Lena Bauer', onTap: () {}));

      expect(
        tester.getSemantics(find.byType(PersonCard)),
        isSemantics(label: 'Lena Bauer', isButton: true),
      );
      handle.dispose();
    });

    testWidgets('long texts and 200% fit into the side panel', (tester) async {
      await show(
        tester,
        SizedBox(
          width: 231,
          child: PersonCard(
            id: 'a',
            name: 'Maximiliane Freifrau von Hohenstein-Schwarzenberg',
            detail: 'maximiliane.von.hohenstein@verwaltung.example.com',
            onTap: () {},
          ),
        ),
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(PersonCard)).width, 231);
    });
  });
}
