import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:material_ui/material_ui.dart';

/// The main button of a form whose work takes a moment, such as a question to the server.
///
/// While [isBusy], a turning ring replaces the words. The button keeps its size, takes no taps, and
/// screen readers say [busyLabel] and that the button is disabled.
class ProgressButton extends StatelessWidget {
  /// Creates the button.
  const ProgressButton({
    required this.label,
    required this.busyLabel,
    required this.isBusy,
    required this.onPressed,
    this.icon,
    super.key,
  });

  /// What the button does.
  final String label;

  /// What is happening while [isBusy], for example "Sending the code".
  final String busyLabel;

  /// Whether the work is going on.
  final bool isBusy;

  /// Called when the button is pressed. Never while [isBusy].
  final VoidCallback onPressed;

  /// Shown before the [label].
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return FilledButton(
      onPressed: isBusy ? null : onPressed,
      // It is only ever disabled while it works, and then it should not look switched off.
      style: FilledButton.styleFrom(
        disabledBackgroundColor: colors.primary,
        disabledForegroundColor: colors.onPrimary,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Stays in the layout, so the button keeps its size.
          Visibility(
            visible: !isBusy,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                if (icon case final icon?) Icon(icon),
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
          ),
          if (isBusy)
            Semantics(
              label: busyLabel,
              liveRegion: true,
              child: ExcludeSemantics(
                child: SizedBox.square(
                  dimension: AppSizes.iconSmall,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.onPrimary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
