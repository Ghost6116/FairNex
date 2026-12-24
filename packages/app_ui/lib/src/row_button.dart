import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:material_ui/material_ui.dart';

/// The style of a `TextButton` that is a whole row of a list or a card.
///
/// Rows lie close together, so the ring of the keyboard focus is inside the row, not around it.
ButtonStyle rowButtonStyle(
  BuildContext context, {
  required double minHeight,
  required EdgeInsetsGeometry padding,
  Color? background,
}) {
  final colors = AppColors.of(context);
  return TextButton.styleFrom(
    foregroundColor: colors.textPrimary,
    backgroundColor: background,
    textStyle: Theme.of(context).textTheme.bodyLarge,
    minimumSize: Size(0, minHeight),
    padding: padding,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadii.listSelection)),
    ),
  ).copyWith(
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: colors.primary, width: 2)
          : BorderSide.none,
    ),
  );
}
