import 'package:app_ui/app_ui.dart' show PickerOption;
import 'package:expense_core/expense_core.dart';
import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';

part 'currencies.g.dart';

/// The currency for a form: `EUR · Euro (€)`, or `CHF · Swiss Franc` when it has no sign of its own.
String currencyLabel(AppLocalizations l10n, String currency) {
  final symbol = currencySymbol(currency);
  final name = '$currency · ${l10n.currencyName(currency)}';
  return symbol == currency ? name : '$name ($symbol)';
}

/// The currency for a narrow place: `EUR (€)`, or `CHF` when it has no sign of its own.
String currencyShortLabel(String currency) {
  final symbol = currencySymbol(currency);
  return symbol == currency ? currency : '$currency ($symbol)';
}

/// All currencies for `showPicker`. Its search finds them by code, name and sign.
List<PickerOption<String>> currencyOptions(AppLocalizations l10n) => [
  for (final currency in currencyExponents.keys)
    PickerOption(value: currency, label: currencyLabel(l10n, currency)),
];

/// The currency that people in [country] pay with. [country] is a code such as `DE`. Null when there is none.
String? currencyOfCountry(String? country) {
  if (country == null || country.length != 2) return null;
  for (final MapEntry(key: currency, value: countries) in _shared.entries) {
    if (countries.contains(country)) return currency;
  }
  return currencyExponents.keys
      .where((currency) => currency.startsWith(country))
      .firstOrNull;
}

/// The currency of the country in the language setting of the device, for example of `en_IE`. Null when the
/// setting names only a language: then a guess would often be wrong.
@riverpod
String? deviceCurrency(Ref ref) => currencyOfCountry(
  WidgetsBinding.instance.platformDispatcher.locales.firstOrNull?.countryCode,
);

/// The countries whose currency does not start with their own code. For all others, ISO 4217 has put the
/// country into the first two letters: `INR` is the rupee of `IN`.
///
/// Compared on 2026-12-23 with the list in Java 25. It differs in two places: El Salvador (SV) pays with the
/// US dollar and no longer with the colón, and Java does not know Kosovo (XK).
const _shared = {
  'AUD': 'CC CX HM KI NF NR TV',
  'CHF': 'LI',
  'DKK': 'FO GL',
  'EUR':
      'AD AT AX BE BG BL CY DE EE ES FI FR GF GP GR HR IE IT LT LU LV MC ME MF MQ MT NL PM PT RE '
      'SI SK SM TF VA XK YT',
  'GBP': 'GG GS IM JE',
  'ILS': 'PS',
  'MAD': 'EH',
  'NOK': 'BV SJ',
  'NZD': 'CK NU PN TK',
  'USD': 'AS BQ EC FM GU IO MH MP PR PW SV TC TL UM VG VI',
  // The first match would be the VED, which is another code for the same money.
  'VES': 'VE',
  'XAF': 'CF CG CM GA GQ TD',
  'XCD': 'AG AI DM GD KN LC MS VC',
  'XCG': 'CW SX',
  'XOF': 'BF BJ CI GW ML NE SN TG',
  'XPF': 'NC PF WF',
};
