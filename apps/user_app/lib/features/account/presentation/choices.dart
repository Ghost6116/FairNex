import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/app_language.dart';
import 'package:user_app/core/l10n/currencies.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';

/// Shows the list of all currencies. Returns the code of the chosen one, or null when the person closes the
/// list.
Future<String?> chooseCurrency(
  BuildContext context,
  WidgetRef ref, {
  required String? selected,
}) async {
  final l10n = AppLocalizations.of(context);
  final options = currencyOptions(l10n);
  // The one of the country is probably wanted. Nobody should have to search for it.
  final ofCountry = ref.read(deviceCurrencyProvider);
  bool isLikely(PickerOption<String> option) => option.value == ofCountry;
  final chosen = await showPicker(
    context,
    title: l10n.defaultCurrency,
    options: [
      ...options.where(isLikely),
      ...options.where((option) => !isLikely(option)),
    ],
    selected: selected,
    search: PickerSearch(
      label: l10n.searchCurrency,
      nothingFound: l10n.currencyNotFound,
    ),
  );
  return chosen?.value;
}

/// Shows the list of the languages. A choice counts at once.
Future<void> chooseLanguage(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final language = ref.read(appLanguageProvider.notifier);
  final chosen = await showPicker(
    context,
    title: l10n.language,
    options: [
      for (final choice in languageChoices)
        PickerOption(value: choice, label: languageLabel(l10n, choice)),
    ],
    selected: ref.read(appLanguageProvider),
  );
  if (chosen != null) language.choose(chosen.value);
}
