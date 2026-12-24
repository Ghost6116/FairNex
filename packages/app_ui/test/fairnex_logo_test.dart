import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:app_ui/app_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/show.dart';

void main() {
  const teal = Color(0xFF0F766E);
  const white = Color(0xFFFFFFFF);
  const mint = Color(0xFF2DD4BF);
  const mintStrong = Color(0xFF14B8A6);
  const nothing = Color(0x00000000);

  /// Draws [logo] and returns a function that reads the colour of one pixel.
  Future<Color Function(int x, int y)> draw(
    WidgetTester tester,
    Widget logo, {
    ThemeData? theme,
  }) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Center(
          child: RepaintBoundary(key: key, child: logo),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    late int width;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      width = image.width;
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      image.dispose();
      return data;
    });
    final pixels = Uint8List.sublistView(bytes!);
    return (int x, int y) {
      final [r, g, b, a] = pixels.sublist(
        4 * (y * width + x),
        4 * (y * width + x) + 4,
      );
      return Color.fromARGB(a, r, g, b);
    };
  }

  for (final (style, tile, upper, lower) in [
    (FairNexLogoStyle.tile, teal, white, mint),
    (FairNexLogoStyle.lightTile, white, teal, mintStrong),
    (FairNexLogoStyle.plain, nothing, teal, mintStrong),
  ]) {
    for (final (name, theme) in [
      ('light', AppTheme.light),
      ('dark', AppTheme.dark),
    ]) {
      testWidgets('${style.name} has the colours of the board, $name', (
        tester,
      ) async {
        final pixel = await draw(
          tester,
          FairNexLogo(size: 128, style: style),
          theme: theme,
        );

        expect(pixel(50, 50), upper, reason: 'upper left half');
        expect(pixel(78, 78), lower, reason: 'lower right half');
        expect(pixel(63, 64), tile, reason: 'the gap in the middle');
        expect(pixel(84, 43), tile, reason: 'the gap goes up to the right');
        expect(pixel(43, 84), tile, reason: 'and down to the left');
        expect(pixel(64, 5), tile, reason: 'beside the coin');
        expect(pixel(2, 2), nothing, reason: 'the round corner');
      });
    }
  }

  // Where a colour starts and ends on the board, in pixels of a logo of 128.
  for (final (style, coinStart, coinEnd, gapStart, gapEnd) in [
    (FairNexLogoStyle.tile, 29.5, 98.5, 58.0, 69.0),
    (FairNexLogoStyle.plain, 14.0, 114.0, 55.6, 71.4),
  ]) {
    testWidgets('${style.name} has the shape of the board', (tester) async {
      final pixel = await draw(tester, FairNexLogo(size: 128, style: style));
      final beside = pixel(5, 64);
      final upper = pixel(50, 50);
      final lower = pixel(78, 78);
      final row = [for (var x = 0; x < 128; x++) pixel(x, 64)];

      expect(row.indexOf(upper), closeTo(coinStart, 1));
      expect(row.lastIndexOf(upper) + 1, closeTo(gapStart, 1));
      expect(row.indexOf(lower), closeTo(gapEnd, 1));
      expect(row.lastIndexOf(lower) + 1, closeTo(coinEnd, 1));
      expect(row.sublist(60, 67), everyElement(beside));
    });
  }

  testWidgets('is never stretched', (tester) async {
    final pixel = await draw(
      tester,
      const SizedBox(width: 200, height: 100, child: FairNexLogo(size: 100)),
    );

    expect(pixel(45, 50), nothing);
    expect(pixel(55, 50), teal);
    expect(pixel(145, 50), teal);
    expect(pixel(155, 50), nothing);
  });

  test('is not smaller than the board allows', () {
    const plain = FairNexLogoStyle.plain;

    expect(() => FairNexLogo(size: 15.9), throwsAssertionError);
    expect(() => FairNexLogo(size: 23.9, style: plain), throwsAssertionError);
    expect(const FairNexLogo(size: 16).size, 16);
    expect(const FairNexLogo(size: 24, style: plain).size, 24);
  });

  testWidgets('screen readers hear the label, or nothing', (tester) async {
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: FairNexLogo(size: 76, semanticLabel: 'FairNex')),
      ),
    );
    expect(
      tester.getSemantics(find.byType(FairNexLogo)),
      isSemantics(label: 'FairNex', isImage: true),
    );

    await tester.pumpWidget(
      const MaterialApp(home: Center(child: FairNexLogo(size: 76))),
    );
    expect(find.semantics.byFlag(ui.SemanticsFlag.isImage), findsNothing);
    handle.dispose();
  });

  testWidgets('FairNexBrand is read as its name, also with large text', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      const SizedBox(width: 120, child: FairNexBrand(name: 'FairNex Admin')),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(FairNexLogo)), const Size.square(34));
    expect(
      tester.getSemantics(find.text('FairNex Admin')),
      isSemantics(label: 'FairNex Admin'),
    );
    expect(find.semantics.byFlag(ui.SemanticsFlag.isImage), findsNothing);
    handle.dispose();
  });
}
