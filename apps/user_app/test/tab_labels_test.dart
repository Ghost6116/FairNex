import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/open_app.dart';

/// In a file of its own, because the real font stays loaded for every test after it.
void main() {
  testWidgets('a small phone with large text shows whole German tab names', (
    tester,
  ) async {
    await tester.runAsync(() {
      final loader = FontLoader('packages/app_ui/Plus Jakarta Sans');
      // The name of the open tab is bolder, and so wider.
      for (final weight in ['SemiBold', 'Bold']) {
        loader.addFont(
          rootBundle.load(
            'packages/app_ui/assets/fonts/PlusJakartaSans-$weight.ttf',
          ),
        );
      }
      return loader.load();
    });
    await openApp(
      tester,
      size: const Size(320, 640),
      locale: const Locale('de'),
      textScale: 2,
    );

    for (final label in ['Gruppen', 'Freunde', 'Aktivität', 'Konto']) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        ),
      );
      await tester.pumpAndSettle();
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        ),
      );
      expect(
        text.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(text.size.width),
        reason: '$label is cut off',
      );
    }
  });
}
