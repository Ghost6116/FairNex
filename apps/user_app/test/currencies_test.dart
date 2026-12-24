import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app_ui/app_ui.dart';
import 'package:expense_core/expense_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/number_symbols_data.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/currencies.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/l10n/generated/app_localizations_de.dart';
import 'package:user_app/core/l10n/generated/app_localizations_en.dart';

void main() {
  final en = AppLocalizationsEn();
  final de = AppLocalizationsDe();

  for (final locale in AppLocalizations.supportedLocales) {
    test('every currency has a name of its own in ${locale.languageCode}', () {
      final l10n = lookupAppLocalizations(locale);
      final names = {
        for (final currency in currencyExponents.keys)
          currency: l10n.currencyName(currency),
      };

      expect(names, hasLength(155));
      for (final MapEntry(key: currency, value: name) in names.entries) {
        // Without a name, the message returns the code.
        expect(name, isNot(currency));
        expect(name.trim(), name);
        expect(name, isNotEmpty);
      }
      expect(names.values.toSet(), hasLength(names.length));
    });
  }

  test('a currency is shown with its code, name and sign', () {
    expect(currencyLabel(en, 'EUR'), 'EUR · Euro (€)');
    expect(currencyLabel(en, 'USD'), r'USD · US Dollar ($)');
    expect(currencyLabel(de, 'USD'), r'USD · US-Dollar ($)');
    // It has no sign of its own, and the code is there already.
    expect(currencyLabel(de, 'CHF'), 'CHF · Schweizer Franken');

    expect(currencyShortLabel('EUR'), 'EUR (€)');
    expect(currencyShortLabel('CHF'), 'CHF');
  });

  test('all of them can be chosen', () {
    final options = currencyOptions(de);

    expect([
      for (final option in options) option.value,
    ], currencyExponents.keys);
    expect(options.first.label, 'AED · VAE-Dirham');
  });

  group('the currency of a country', () {
    test('is right for some countries', () {
      for (final (country, currency) in const [
        ('DE', 'EUR'),
        ('AT', 'EUR'),
        ('CH', 'CHF'),
        ('LI', 'CHF'),
        ('GB', 'GBP'),
        ('US', 'USD'),
        ('IN', 'INR'),
        ('PL', 'PLN'),
        ('CZ', 'CZK'),
        ('TR', 'TRY'),
        ('HR', 'EUR'),
        ('BG', 'EUR'),
        ('SN', 'XOF'),
        ('VE', 'VES'),
        ('MX', 'MXN'),
        ('SV', 'USD'),
      ]) {
        expect(currencyOfCountry(country), currency, reason: country);
      }
    });

    // The package has the country in only some of its language settings, so it can only check the result.
    test('is the one that the package intl knows', () {
      final settings = {
        for (final MapEntry(key: locale, value: symbols)
            in numberFormatSymbols.entries)
          if (RegExp(r'_([A-Z]{2})$').firstMatch(locale) case final match?)
            match[1]!: (symbols as dynamic).DEF_CURRENCY_CODE as String,
      };

      expect(settings.length, greaterThan(15));
      expect({
        for (final country in settings.keys)
          country: currencyOfCountry(country),
      }, settings);
    });

    test('every currency is the one of a country', () {
      final alphabet = [
        for (var i = 0; i < 26; i++) String.fromCharCode(65 + i),
      ];
      final found = {
        for (final first in alphabet)
          for (final second in alphabet) ?currencyOfCountry('$first$second'),
      };

      expect(currencyExponents.keys.toSet().difference(found), {
        // El Salvador pays with the US dollar.
        'SVC',
        // Another code for the VES.
        'VED',
      });
    });

    test('is unknown without a country', () {
      for (final country in [null, '', 'D', 'QQ', '419', 'de']) {
        expect(currencyOfCountry(country), isNull, reason: '$country');
      }
    });
  });

  testWidgets('the device suggests the currency of its country', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    for (final (locales, currency) in const [
      ([Locale('de', 'DE')], 'EUR'),
      // English in Germany, as many people set it.
      ([Locale('en', 'DE')], 'EUR'),
      ([Locale('en', 'IN'), Locale('en', 'US')], 'INR'),
      // Firefox leaves out the country and then adds English.
      ([Locale('de'), Locale('en', 'US')], null),
      ([Locale('es', '419')], null),
    ]) {
      tester.platformDispatcher.localesTestValue = locales;

      expect(
        ProviderContainer.test().read(deviceCurrencyProvider),
        currency,
        reason: '$locales',
      );
    }
  });

  testWidgets(
    'people find theirs by code, name or sign, whatever keyboard they '
    'have',
    (tester) async {
      String? chosen;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => chosen = (await showPicker(
                context,
                title: 'Currency',
                options: currencyOptions(de),
                selected: 'EUR',
                search: const PickerSearch(
                  label: 'Search',
                  nothingFound: 'None',
                ),
              ))?.value,
              child: const Text('Open'),
            ),
          ),
        ),
      );

      for (final (query, code) in const [
        ('chf', 'CHF'),
        ('us dollar', 'USD'),
        ('turkische', 'TRY'),
        ('TÜRKISCHE', 'TRY'),
        ('zloty', 'PLN'),
        ('cordoba', 'NIO'),
        ('€', 'EUR'),
        ('ind rup', 'INR'),
      ]) {
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), query);
        await tester.pumpAndSettle();
        await tester.tap(find.text(currencyLabel(de, code)));
        await tester.pumpAndSettle();
        expect(chosen, code, reason: query);
      }
    },
  );

  // For a character that the font does not have, the web app would load another font from Google.
  test('the font of the app has every character of the texts', () {
    final font = _charactersOf(
      File('../../packages/app_ui/lib/assets/fonts/PlusJakartaSans-Regular.ttf')
          .readAsBytesSync(),
    );
    expect(font, containsAll('aZ€ł-'.runes));

    // They need no letter shape, and Flutter's engine for the web does not look for them in another font: the
    // line break, and the soft hyphen, which only says where a word may be divided.
    const withoutShape = {0x0A, 0xAD};
    for (final language in ['en', 'de']) {
      final texts = jsonDecode(
        File('lib/core/l10n/app_$language.arb').readAsStringSync(),
      ) as Map<String, Object?>;
      final missing = {
        for (final MapEntry(:key, :value) in texts.entries)
          if (!key.startsWith('@'))
            for (final character in (value! as String).runes)
              if (!withoutShape.contains(character) &&
                  !font.contains(character))
                String.fromCharCode(character),
      };
      expect(missing, isEmpty, reason: language);
    }
  });
}

/// The characters of a TrueType font, from its table `cmap` in the format 4.
Set<int> _charactersOf(Uint8List font) {
  final data = ByteData.sublistView(font);
  final table = [
    for (var i = 0; i < data.getUint16(4); i++)
      if (latin1.decode(font.sublist(12 + i * 16, 16 + i * 16)) == 'cmap')
        data.getUint32(20 + i * 16),
  ].single;
  final start = [
    for (var i = 0; i < data.getUint16(table + 2); i++)
      table + data.getUint32(table + 8 + i * 8),
  ].firstWhere((start) => data.getUint16(start) == 4);
  final size = data.getUint16(start + 6);
  return {
    for (var i = 0; i < size; i += 2)
      for (
        var character = data.getUint16(start + 16 + size + i);
        character <= data.getUint16(start + 14 + i);
        character++
      )
        character,
  };
}
