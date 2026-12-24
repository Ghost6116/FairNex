import 'package:app_ui/src/app_icons.dart';
import 'package:app_ui/src/row_button.dart';
import 'package:app_ui/src/spoken_text.dart';
import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:material_ui/material_ui.dart';

/// A card with rows, usually [SettingsTile]s. Its title stands above the card, and inside of it from
/// [AppBreakpoints.expanded].
class SettingsCard extends StatelessWidget {
  /// Creates the card.
  const SettingsCard({required this.children, this.title, super.key});

  /// Name of the section.
  final String? title;

  /// The rows.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;
    final heading = title == null
        ? null
        : Semantics(
            header: true,
            child: Text(title!, style: Theme.of(context).textTheme.titleLarge),
          );
    // The rows add 10 px themselves, so their content starts at AppSpacing.cardPadding.
    const side = 6.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isWide && heading != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 10),
            child: heading,
          ),
        Card(
          // Otherwise screen readers read the whole card as one long sentence.
          semanticContainer: false,
          child: Padding(
            padding: isWide && heading != null
                ? const EdgeInsets.fromLTRB(side, 16, side, 8)
                : const EdgeInsets.symmetric(horizontal: side, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isWide && heading != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                    child: heading,
                  ),
                ...children,
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A row that opens something, usually of a [SettingsCard]: icon, name, current value and an arrow.
///
/// When name and value do not fit next to each other, the value moves below the name.
class SettingsTile extends StatelessWidget {
  /// Creates the row.
  const SettingsTile({
    required this.label,
    required this.onTap,
    this.icon,
    this.value,
    super.key,
  });

  /// Stands for the setting.
  final IconData? icon;

  /// Name of the setting.
  final String label;

  /// What is set now.
  final String? value;

  /// Called when the row is pressed.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return TextButton(
      onPressed: onTap,
      style: rowButtonStyle(
        context,
        minHeight: AppSizes.settingsRow,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      child: Row(
        spacing: 14,
        children: [
          if (icon case final icon?)
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.muted,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: AppSizes.iconSmall,
                color: colors.textSecondary,
              ),
            ),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 2,
              children: [
                Text(label, semanticsLabel: spoken(label)),
                if (value case final value?)
                  Text(
                    value,
                    semanticsLabel: spoken(value),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.textSecondary),
                  ),
              ],
            ),
          ),
          Icon(
            AppIcons.chevronRight,
            size: AppSizes.iconSmall,
            color: colors.textTertiary,
          ),
        ],
      ),
    );
  }
}
