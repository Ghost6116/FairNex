import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A text field with its label above the box, and a line for help or an error below it.
class LabeledField extends StatelessWidget {
  /// Creates a field.
  const LabeledField({
    required this.label,
    this.controller,
    this.focusNode,
    this.helperText,
    this.errorText,
    this.errorCount = 0,
    this.hintText,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.maxLength,
    this.autocorrect = true,
    this.autofocus = false,
    this.prefix,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  /// Name of the field. Screen readers say it together with the text in the field.
  final String label;

  /// Holds the text.
  final TextEditingController? controller;

  /// Moves the focus to the field, for example after an error.
  final FocusNode? focusNode;

  /// Explains the field. Hidden while there is an [errorText].
  final String? helperText;

  /// Says what is wrong and turns the outline red. Screen readers say it when it appears or changes.
  final String? errorText;

  /// Number of errors so far. When it grows, screen readers say the [errorText] again, even if the words
  /// are the same. Without it nobody hears that the next try failed too.
  final int errorCount;

  /// An example, shown while the field is empty.
  final String? hintText;

  /// The keyboard that phones show.
  final TextInputType? keyboardType;

  /// The Enter key of the keyboard on phones.
  final TextInputAction? textInputAction;

  /// What the phone or browser may fill in, from `AutofillHints`.
  final Iterable<String>? autofillHints;

  /// Change the text while it is typed or pasted. They run before [maxLength] cuts it off.
  final List<TextInputFormatter>? inputFormatters;

  /// Longest text the field takes. There is no counter.
  final int? maxLength;

  /// Whether the keyboard may change words. Turn it off for addresses and codes.
  final bool autocorrect;

  /// Whether the field has the focus as soon as it appears.
  final bool autofocus;

  /// Shown in the box before the text, for example an icon.
  final Widget? prefix;

  /// Shown in the box after the text, for example an icon button.
  final Widget? suffix;

  /// Called after every change by the user.
  final ValueChanged<String>? onChanged;

  /// Called when the user presses Enter.
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final caption = Theme.of(context).textTheme.bodySmall!;
    final hasError = errorText != null;
    final message = errorText ?? helperText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        // The field itself carries the label for screen readers.
        ExcludeSemantics(
          child: Text(
            label,
            style: caption.copyWith(color: colors.textSecondary),
          ),
        ),
        Semantics(
          container: true,
          label: label,
          hint: message,
          validationResult: hasError
              ? SemanticsValidationResult.invalid
              : SemanticsValidationResult.none,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            autofillHints: autofillHints,
            inputFormatters: inputFormatters,
            maxLength: maxLength,
            autocorrect: autocorrect,
            autofocus: autofocus,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            decoration: InputDecoration(
              hintText: hintText,
              counterText: '',
              // Only for the red outline. Material's own error line is not announced everywhere.
              error: hasError ? const SizedBox.shrink() : null,
              prefixIcon: prefix,
              suffixIcon: suffix,
            ),
          ),
        ),
        if (message != null)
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
