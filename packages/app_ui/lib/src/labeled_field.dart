import 'dart:async';

import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A text field with its label above the box, and a line for help or an error below it.
///
/// After an error the person types on at once: the field keeps the focus on Enter and takes it back from
/// the button of the form (see [errorCount]).
class LabeledField extends StatefulWidget {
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

  /// Moves the focus to the field. Not needed for errors, see [errorCount].
  final FocusNode? focusNode;

  /// Explains the field. Hidden while there is an [errorText].
  final String? helperText;

  /// Says what is wrong and turns the outline red. Screen readers say it when it appears or changes.
  final String? errorText;

  /// Number of errors so far. When it grows, the field takes the focus, and screen readers say the
  /// [errorText] again, even if the words are the same. Without it nobody hears that the next try failed too.
  ///
  /// When several fields of a form are wrong, count up only the first one.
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

  /// Called when the user presses Enter. The field keeps the focus, unless [textInputAction] moves it to
  /// another field.
  final ValueChanged<String>? onSubmitted;

  @override
  State<LabeledField> createState() => _LabeledFieldState();
}

/// The Enter key that a field with [LabeledField.onSubmitted] asks the platform for.
///
/// After "Send" or "Done", Flutter closes the text input and opens it again, even if the field keeps the
/// focus. The web engine then takes the browser's focus out of the field, and what the person types is
/// lost. After an unspecified action the input stays open. Phones show their usual Enter key for it.
@visibleForTesting
TextInputAction? enterKeyFor(TextInputAction? wanted, {required bool isWeb}) =>
    isWeb ? TextInputAction.unspecified : wanted;

/// Whether a field that another layout has moved must give up the focus for a moment and take it again.
///
/// The web engine builds a new input for it and leaves the browser's focus outside, while Flutter believes that
/// nothing has changed. On phones the keyboard would go down and come up again for nothing.
@visibleForTesting
bool refocusesAfterMove = kIsWeb;

class _LabeledFieldState extends State<LabeledField> {
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  Timer? _focusTimer;
  var _hadFocus = false;
  var _keepsCaret = false;

  @override
  void didUpdateWidget(LabeledField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.errorCount > oldWidget.errorCount) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _takeFocusBack());
    }
  }

  @override
  void deactivate() {
    _hadFocus = _focus.hasFocus;
    super.deactivate();
  }

  /// Another layout has moved the field, for example in a window that became narrow.
  @override
  void activate() {
    super.activate();
    if (!_hadFocus || !refocusesAfterMove) return;
    _keepsCaret = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.unfocus();
      // After a frame without the focus.
      WidgetsBinding.instance.addPostFrameCallback((_) => _takeFocusBack());
    });
  }

  @override
  void dispose() {
    _focusTimer?.cancel();
    _ownFocus?.dispose();
    super.dispose();
  }

  void _takeFocusBack() {
    if (!mounted || _focus.hasFocus) return;
    // In a browser, a tap on a button takes the focus from the field. The web engine cleans up after that in
    // a timer. A field that has the focus back by then loses it again, and for good.
    _focusTimer?.cancel();
    _focusTimer = Timer(Duration.zero, () {
      // A page that is just closing must not open the keyboard.
      if (ModalRoute.isCurrentOf(context) ?? true) _focus.requestFocus();
    });
  }

  void _submit(String text) {
    // Flutter gives the focus up on Enter. The keyboard of a phone would go down now and come up again with
    // an error.
    _focus.requestFocus();
    widget.onSubmitted!(text);
  }

  @override
  Widget build(BuildContext context) {
    final LabeledField(
      :label,
      :helperText,
      :errorText,
      :textInputAction,
      :onSubmitted,
    ) = widget;
    final staysOnEnter =
        onSubmitted != null &&
        textInputAction != TextInputAction.next &&
        textInputAction != TextInputAction.previous;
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
            controller: widget.controller,
            focusNode: _focus,
            keyboardType: widget.keyboardType,
            textInputAction: staysOnEnter
                ? enterKeyFor(textInputAction, isWeb: kIsWeb)
                : textInputAction,
            // Flutter marks the whole text in browsers and on computers. The next key would then replace
            // what the person wants to correct.
            selectAllOnFocus: hasError || _keepsCaret ? false : null,
            autofillHints: widget.autofillHints,
            inputFormatters: widget.inputFormatters,
            maxLength: widget.maxLength,
            autocorrect: widget.autocorrect,
            autofocus: widget.autofocus,
            onChanged: widget.onChanged,
            onSubmitted: staysOnEnter ? _submit : onSubmitted,
            decoration: InputDecoration(
              hintText: widget.hintText,
              counterText: '',
              // Only for the red outline. Material's own error line is not announced everywhere.
              error: hasError ? const SizedBox.shrink() : null,
              prefixIcon: widget.prefix,
              suffixIcon: widget.suffix,
            ),
          ),
        ),
        if (message != null)
          Semantics(
            // Only a new live region is read again when its words stay the same.
            key: ValueKey(widget.errorCount),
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
