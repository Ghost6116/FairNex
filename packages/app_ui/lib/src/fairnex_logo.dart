import 'dart:math' as math;

import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// What the coin of a [FairNexLogo] lies on.
enum FairNexLogoStyle {
  /// A teal tile, for light and dark pages.
  tile,

  /// A white tile, for teal backgrounds.
  lightTile,

  /// Nothing. Only for light backgrounds.
  plain,
}

/// The FairNex logo "Even split": a coin cut into two equal halves.
///
/// Its colours are the same in light and dark mode. Keep a quarter of [size] free around it. The name
/// next to it is ordinary text.
class FairNexLogo extends StatelessWidget {
  /// Creates the logo. It is at least 16 px wide with a tile and 24 px without one.
  const FairNexLogo({
    required this.size,
    this.style = FairNexLogoStyle.tile,
    this.semanticLabel,
    super.key,
  }) : assert(
         size >= (style == FairNexLogoStyle.plain ? 24 : 16),
         'The logo is not readable at this size',
       );

  /// Width and height.
  final double size;

  /// The background that belongs to the logo.
  final FairNexLogoStyle style;

  /// What screen readers say. Leave it out where the name FairNex stands next to the logo.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final logo = CustomPaint(
      size: Size.square(size),
      painter: _LogoPainter(style),
    );
    if (semanticLabel == null) return logo;
    return Semantics(
      container: true,
      image: true,
      label: semanticLabel,
      child: logo,
    );
  }
}

/// The logo with the name next to it, for the top of a panel or a card.
class FairNexBrand extends StatelessWidget {
  /// Creates the brand.
  const FairNexBrand({required this.name, super.key});

  /// The name of the product.
  final String name;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      const FairNexLogo(size: 34),
      Flexible(
        child: Text(name, style: Theme.of(context).textTheme.titleLarge),
      ),
    ],
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.style);

  final FairNexLogoStyle style;

  // Measured on the logo board, as parts of the logo's width.
  static const double _tileRadius = 0.281;
  static const double _coinOnTile = 0.54;
  static const double _coinAlone = 0.783;

  /// Space between the halves, as a part of the coin's width.
  static const double _gap = 0.112;

  @override
  void paint(Canvas canvas, Size size) {
    // A square also when the parent asks for another shape: the logo is never stretched.
    final side = size.shortestSide;
    final center = size.center(Offset.zero);
    final teal = AppColors.light.primary;
    final white = AppColors.light.onPrimary;
    final (tile, upperHalf, lowerHalf) = switch (style) {
      FairNexLogoStyle.tile => (teal, white, AppColors.dark.primary),
      FairNexLogoStyle.lightTile => (white, teal, AppColors.logoMintStrong),
      FairNexLogoStyle.plain => (null, teal, AppColors.logoMintStrong),
    };

    if (tile != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: center, width: side, height: side),
          Radius.circular(side * _tileRadius),
        ),
        Paint()..color = tile,
      );
    }

    final coin = Rect.fromCircle(
      center: center,
      radius: side * (tile == null ? _coinAlone : _coinOnTile) / 2,
    );
    const upperLeft = -math.pi * 3 / 4;
    canvas
      ..drawPath(_half(coin, upperLeft), Paint()..color = upperHalf)
      ..drawPath(_half(coin, upperLeft + math.pi), Paint()..color = lowerHalf);
  }

  /// The part of the [coin] on the side of [direction]: an arc, closed by the straight cut.
  static Path _half(Rect coin, double direction) {
    final halfAngle = math.acos(_gap);
    return Path()
      ..addArc(coin, direction - halfAngle, 2 * halfAngle)
      ..close();
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => oldDelegate.style != style;
}
