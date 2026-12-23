import 'dart:math' as math;

import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:flutter/widgets.dart';

/// The body of a page with a form: the fields at the top, the main button at the bottom.
///
/// Use it as the body of a `Scaffold`. When the keyboard or large text leaves too little room,
/// everything scrolls. On tablets the form stays in the middle and gets no wider than [maxWidth].
class FormFrame extends StatelessWidget {
  /// Creates the frame.
  const FormFrame({required this.child, this.footer, super.key});

  /// The form. It gets all the height above the [footer]: a `Column` starts at the top, and a `Center`
  /// puts its content in the middle.
  final Widget child;

  /// Stays at the bottom of the page, for example the main button.
  final Widget? footer;

  /// Widest form, without the space at its edges.
  static const double maxWidth = 480;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (context, constraints) {
        // As padding, not as a ConstrainedBox: Flutter asks how high the form is for the width between
        // the paddings, but ignores a ConstrainedBox. Long texts would overflow.
        final side = math.max(
          AppSpacing.formPaddingMobile,
          (constraints.maxWidth - maxWidth) / 2,
        );
        return CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(side, 8, side, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: child),
                    if (footer case final footer?)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacing.sectionGap,
                        ),
                        child: footer,
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
