import 'package:app_ui/app_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';

/// Shows with made-up people what FairNex is for: who owes whom. It is marked as an example.
class ExampleCard extends StatelessWidget {
  const ExampleCard({required this.rows, super.key});

  /// How many of the three people to show.
  final int rows;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = AppColors.of(context);
    final tones = colors.avatarTones;
    final people = [
      _Example(
        name: l10n.exampleName1,
        group: l10n.exampleGroup1,
        amount: l10n.exampleAmount1,
        owesYou: true,
        tone: tones[1],
      ),
      _Example(
        name: l10n.exampleName2,
        group: l10n.exampleGroup2,
        amount: l10n.exampleAmount2,
        owesYou: false,
        tone: tones[2],
      ),
      _Example(
        name: l10n.exampleName3,
        group: l10n.exampleGroup3,
        amount: l10n.exampleAmount3,
        owesYou: true,
        tone: tones[4],
      ),
    ];

    // Read aloud, the details would sound like real debts.
    return Semantics(
      container: true,
      label: l10n.exampleDescription,
      child: ExcludeSemantics(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  l10n.exampleBadge,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: colors.textTertiary),
                ),
                for (final person in people.take(rows)) _ExampleRow(person),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Example {
  const _Example({
    required this.name,
    required this.group,
    required this.amount,
    required this.owesYou,
    required this.tone,
  });

  final String name;
  final String group;
  final String amount;
  final bool owesYou;
  final AvatarTone tone;
}

class _ExampleRow extends StatelessWidget {
  const _ExampleRow(this.example);

  final _Example example;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    // Side by side, large text would break in the middle of words and amounts.
    final isStacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final debt = Column(
      crossAxisAlignment: isStacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      spacing: 2,
      children: [
        Text(
          example.owesYou ? l10n.owesYou : l10n.youOwe,
          style: text.labelSmall?.copyWith(color: colors.textSecondary),
        ),
        Text(
          example.amount,
          style: AppTypography.amountSmall.copyWith(
            color: example.owesYou ? colors.positive : colors.negative,
          ),
        ),
      ],
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.listRow),
      child: Row(
        spacing: 12,
        children: [
          CircleAvatar(
            radius: AppSizes.avatar / 2,
            backgroundColor: example.tone.background,
            child: Text(
              example.name.substring(0, 1),
              // The circle does not grow with the text size of the person, so the letter must not either.
              textScaler: TextScaler.noScaling,
              style: text.titleSmall?.copyWith(color: example.tone.foreground),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(example.name, style: text.titleSmall),
                Text(
                  example.group,
                  style: text.bodySmall?.copyWith(color: colors.textSecondary),
                ),
                if (isStacked) debt,
              ],
            ),
          ),
          if (!isStacked) debt,
        ],
      ),
    );
  }
}
