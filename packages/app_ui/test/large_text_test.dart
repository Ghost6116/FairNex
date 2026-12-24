import 'package:app_ui/app_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/show.dart';

void main() {
  testWidgets('text counts as large from 150%', (tester) async {
    for (final (textScale, isLarge) in [
      (1.0, false),
      (1.4, false),
      (1.5, true),
      (2.0, true),
    ]) {
      await show(tester, const Text('Below'), textScale: textScale);
      expect(
        hasLargeText(tester.element(find.text('Below'))),
        isLarge,
        reason: '$textScale',
      );
    }
  });
}
