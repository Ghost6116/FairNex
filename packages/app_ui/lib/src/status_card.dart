import 'dart:math' as math;

import 'package:app_ui/src/spoken_text.dart';
import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:material_ui/material_ui.dart';

/// How a status is meant. Never the only sign: the icon and the words say the same.
enum StatusTone {
  /// All is well.
  positive,

  /// The person has to do something, or something went wrong.
  negative,

  /// It goes on by itself, for example without a connection.
  neutral,

  /// A note that is neither good nor bad.
  info,
}

/// A coloured card that says how something stands, for example the sync.
class StatusCard extends StatelessWidget {
  /// Creates the card.
  const StatusCard({
    required this.icon,
    required this.title,
    required this.tone,
    this.text,
    this.actions = const [],
    super.key,
  });

  /// Shows the status without words.
  final IconData icon;

  /// The status in a few words.
  final String title;

  /// More about it.
  final String? text;

  /// Colours of the card.
  final StatusTone tone;

  /// Buttons below the words. They move to the next line when there is no room.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final styles = Theme.of(context).textTheme;
    final (background, titleColor, textColor) = switch (tone) {
      StatusTone.positive => (
        colors.positiveContainer,
        colors.positive,
        colors.positive,
      ),
      StatusTone.negative => (
        colors.negativeContainer,
        colors.negative,
        colors.negative,
      ),
      StatusTone.neutral => (
        colors.muted,
        colors.textPrimary,
        colors.textSecondary,
      ),
      StatusTone.info => (
        colors.primaryContainer,
        colors.onContainer,
        colors.onContainer,
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            _LineIcon(icon, color: titleColor, line: styles.titleSmall!),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    semanticsLabel: spoken(title),
                    style: styles.titleSmall?.copyWith(color: titleColor),
                  ),
                  if (text case final text?)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        text,
                        semanticsLabel: spoken(text),
                        style: styles.bodySmall?.copyWith(color: textColor),
                      ),
                    ),
                  if (actions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(spacing: 8, children: actions),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The same as a [StatusCard] in one quiet line. Only the icon has the colour of the [tone].
class StatusLine extends StatelessWidget {
  /// Creates the line.
  const StatusLine({
    required this.icon,
    required this.text,
    required this.tone,
    super.key,
  });

  /// Shows the status without words.
  final IconData icon;

  /// The status in a few words.
  final String text;

  /// Colour of the icon.
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = Theme.of(context).textTheme.bodySmall!;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        _LineIcon(
          icon,
          color: switch (tone) {
            StatusTone.positive => colors.positive,
            StatusTone.negative => colors.negative,
            StatusTone.neutral => colors.textSecondary,
            StatusTone.info => colors.primary,
          },
          line: style,
        ),
        Flexible(
          child: Padding(
            // One line is 2 px lower than the icon.
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              text,
              semanticsLabel: spoken(text),
              style: style.copyWith(color: colors.textSecondary),
            ),
          ),
        ),
      ],
    );
  }
}

/// An icon in the middle of the first line of the text next to it, also when the text is large.
class _LineIcon extends StatelessWidget {
  const _LineIcon(this.icon, {required this.color, required this.line});

  final IconData icon;
  final Color color;
  final TextStyle line;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: math.max(
      AppSizes.iconSmall,
      MediaQuery.textScalerOf(context).scale(line.fontSize!) * line.height!,
    ),
    child: Icon(icon, size: AppSizes.iconSmall, color: color),
  );
}
