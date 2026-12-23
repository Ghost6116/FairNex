import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/log/app_log.dart';

part 'app_language.g.dart';

/// Keeps the chosen language on the device.
class LanguageStore {
  LanguageStore._(this._preferences, this.saved);

  /// Reads the saved choice. Never fails: without it, the app speaks the language of the device.
  static Future<LanguageStore> open(SharedPreferencesAsync preferences) async {
    String? code;
    try {
      code = await preferences.getString(_key);
    } catch (error, stackTrace) {
      _logFailure(error, stackTrace);
    }
    return LanguageStore._(
      preferences,
      AppLocalizations.supportedLocales
          .where((locale) => locale.languageCode == code)
          .firstOrNull,
    );
  }

  static const _key = 'language';

  final SharedPreferencesAsync _preferences;

  /// The choice at the start of the app. Null: the language of the device.
  final Locale? saved;

  /// Saves the choice. When that fails, it only counts until the app ends.
  Future<void> save(Locale? language) async {
    try {
      await (language == null
          ? _preferences.remove(_key)
          : _preferences.setString(_key, language.languageCode));
    } catch (error, stackTrace) {
      _logFailure(error, stackTrace);
    }
  }

  static void _logFailure(Object error, StackTrace stackTrace) => logProblem(
    'The chosen language could not be read or saved',
    code: '${error.runtimeType}',
    stackTrace: stackTrace,
  );
}

/// Where the choice is saved. `main` puts in the real one, because reading it takes a moment and the app
/// must not start in the wrong language.
@Riverpod(keepAlive: true)
LanguageStore languageStore(Ref ref) =>
    throw UnsupportedError('Override languageStoreProvider at the start.');

/// The language that the person has chosen. Null: the language of the device.
@Riverpod(keepAlive: true)
class AppLanguage extends _$AppLanguage {
  @override
  Locale? build() => ref.watch(languageStoreProvider).saved;

  /// Changes the language of the app at once and for every later start.
  void choose(Locale? language) {
    state = language;
    unawaited(ref.read(languageStoreProvider).save(language));
  }
}
