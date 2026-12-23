import 'package:app_ui/app_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/router/tab_app_bar.dart';

void main() {
  for (final platform in TargetPlatform.values) {
    testWidgets('the title is large and on the left on ${platform.name}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          // The app bar reads the platform from the theme, and AppTheme.light is built only once.
          theme: AppTheme.light.copyWith(platform: platform),
          home: const Scaffold(appBar: TabAppBar(title: 'Groups')),
        ),
      );

      final title = find.text('Groups');
      final style = tester.renderObject<RenderParagraph>(title).text.style!;
      expect(style.fontSize, AppTypography.titleLarge.fontSize);
      expect(style.fontWeight, AppTypography.titleLarge.fontWeight);
      expect(tester.getTopLeft(title).dx, 20);
      expect(tester.getSize(find.byType(AppBar)).height, AppSizes.appBar);
    });
  }
}
