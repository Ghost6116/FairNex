import 'package:app_ui/src/app_icons.dart';
import 'package:app_ui/src/spoken_text.dart';
import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// A field whose value comes from a list. It looks like a `LabeledField` with an arrow, but it is a button:
/// a press opens the list, and so do Enter and Space.
class SelectField extends StatefulWidget {
  /// Creates a field.
  const SelectField({
    required this.label,
    required this.value,
    required this.onPressed,
    this.hintText,
    this.helperText,
    this.errorText,
    this.errorCount = 0,
    super.key,
  });

  /// Name of the field. Screen readers say it together with the [value].
  final String label;

  /// What is chosen now. Null: nothing yet.
  final String? value;

  /// Opens the list.
  final VoidCallback onPressed;

  /// Shown while there is no [value].
  final String? hintText;

  /// Explains the field. Hidden while there is an [errorText].
  final String? helperText;

  /// Says what is wrong and turns the outline red. Screen readers say it when it appears or changes.
  final String? errorText;

  /// Number of errors so far. When it grows, the field takes the focus, scrolls into view, and screen
  /// readers say the [errorText] again. When several fields of a form are wrong, count up only the first.
  final int errorCount;

  @override
  State<SelectField> createState() => _SelectFieldState();
}

class _SelectFieldState extends State<SelectField> {
  final _focus = FocusNode();
  var _hasFocus = false;
  var _isHovered = false;

  @override
  void didUpdateWidget(SelectField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.errorCount > oldWidget.errorCount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
          _focus,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SelectField(:label, :value, :hintText, :helperText, :errorText) =
        widget;

    return _FieldFrame(
      label: label,
      message: errorText ?? helperText,
      hasError: errorText != null,
      errorCount: widget.errorCount,
      child: Semantics(
        container: true,
        button: true,
        label: spoken(label),
        value: value ?? hintText,
        hint: errorText ?? helperText,
        validationResult: errorText != null
            ? SemanticsValidationResult.invalid
            : SemanticsValidationResult.none,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            focusNode: _focus,
            onTap: widget.onPressed,
            onFocusChange: (hasFocus) => setState(() => _hasFocus = hasFocus),
            onHover: (isHovered) => setState(() => _isHovered = isHovered),
            // The box shows all of this itself, and would hide most of it.
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: ExcludeSemantics(
              child: InputDecorator(
                isEmpty: value == null,
                isFocused: _hasFocus,
                isHovering: _isHovered,
                decoration: InputDecoration(
                  // Behind a value, a long hint would still make the box higher.
                  hintText: value == null ? hintText : null,
                  error: errorText == null ? null : const SizedBox.shrink(),
                  suffixIcon: const Padding(
                    padding: EdgeInsetsDirectional.only(start: 8, end: 16),
                    child: Icon(AppIcons.chevronDown, size: AppSizes.icon),
                  ),
                ),
                child: value == null
                    ? null
                    : Text(value, style: Theme.of(context).textTheme.bodyLarge),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A value that belongs to a form but cannot be changed there. Its pale outline and text tell it from a
/// field, and for screen readers it is only text.
class ReadOnlyField extends StatelessWidget {
  /// Creates the field.
  const ReadOnlyField({
    required this.label,
    required this.value,
    this.helperText,
    super.key,
  });

  /// Name of the value.
  final String label;

  /// The value.
  final String value;

  /// Explains the value, for example why it cannot be changed.
  final String? helperText;

  @override
  Widget build(BuildContext context) => _FieldFrame(
    label: label,
    message: helperText,
    child: Semantics(
      container: true,
      label: label,
      value: value,
      child: ExcludeSemantics(
        child: InputDecorator(
          decoration: const InputDecoration(enabled: false),
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: AppColors.of(context).textSecondary),
          ),
        ),
      ),
    ),
  );
}

/// The label above a box and the line below it, as in `LabeledField`.
class _FieldFrame extends StatelessWidget {
  const _FieldFrame({
    required this.label,
    required this.message,
    required this.child,
    this.hasError = false,
    this.errorCount = 0,
  });

  final String label;
  final String? message;
  final Widget child;
  final bool hasError;
  final int errorCount;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final caption = Theme.of(context).textTheme.bodySmall!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        // The box itself carries the label for screen readers.
        ExcludeSemantics(
          child: Text(
            label,
            style: caption.copyWith(color: colors.textSecondary),
          ),
        ),
        child,
        if (message case final message?)
          Semantics(
            // Only a new live region is read again when its words stay the same.
            key: ValueKey(errorCount),
            container: true,
            liveRegion: hasError,
            child: Text(
              message,
              style: caption.copyWith(
                color: hasError ? colors.negative : colors.textTertiary,
              ),
            ),
          ),
      ],
    );
  }
}
