import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/app_language.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';

/// All languages of the app in one line, each under its own name: "English · Deutsch".
class LanguageSwitch extends ConsumerWidget {
  const LanguageSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = AppLocalizations.of(context).localeName;

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (index, language)
            in AppLocalizations.supportedLocales.indexed) ...[
          if (index > 0)
            ExcludeSemantics(
              child: Text(
                '·',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: AppColors.of(context).textSecondary),
              ),
            ),
          _LanguageButton(
            name: lookupAppLocalizations(language).languageName,
            isOpen: language.languageCode == open,
            onPressed: () =>
                ref.read(appLanguageProvider.notifier).choose(language),
          ),
        ],
      ],
    );
  }
}

class _LanguageButton extends StatelessWidget {
  const _LanguageButton({
    required this.name,
    required this.isOpen,
    required this.onPressed,
  });

  final String name;
  final bool isOpen;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return MergeSemantics(
      child: Semantics(
        selected: isOpen,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: isOpen ? colors.textPrimary : colors.textSecondary,
            minimumSize: const Size(48, AppSizes.buttonSmall),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            // Underlined, because the colour alone is too weak a sign.
            textStyle: Theme.of(context).textTheme.labelSmall?.copyWith(
              decoration: isOpen ? TextDecoration.underline : null,
            ),
          ),
          child: Text(name),
        ),
      ),
    );
  }
}
