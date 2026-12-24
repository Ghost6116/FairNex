import 'package:flutter/foundation.dart';
import 'package:user_app/core/sync/text_line.dart';

/// What a person has said about themselves.
@immutable
class Profile {
  const Profile({
    required this.id,
    this.displayName,
    this.defaultCurrency,
    this.locale,
  });

  /// The longest name, in characters as the server counts them: an emoji is one or more of them.
  static const maxNameLength = 50;

  /// The id of the person at the server.
  final String id;

  /// Null until the person has set it.
  final String? displayName;

  /// The ISO 4217 code for new groups. Null until the person has set it.
  final String? defaultCurrency;

  /// The language, for example `de`. Null: the one of the device.
  final String? locale;

  /// Whether the person can use the app: friends need a name, and amounts a currency.
  bool get isSetUp => displayName != null && defaultCurrency != null;

  @override
  bool operator ==(Object other) =>
      other is Profile &&
      other.id == id &&
      other.displayName == displayName &&
      other.defaultCurrency == defaultCurrency &&
      other.locale == locale;

  @override
  int get hashCode => Object.hash(id, displayName, defaultCurrency, locale);
}

/// Whether the person still has to fill in the profile.
enum ProfileSetup {
  /// The app does not know the profile yet: it is loading, or has never reached the server for this person.
  /// The sync status tells which.
  unknown,

  /// The name or the currency is missing.
  missing,

  /// The person can use the app.
  done,
}

/// What is wrong with a name.
enum NameProblem { empty, tooLong }

/// Checks a [typed] name. Null means that it can be saved.
NameProblem? nameProblemOf(String typed) =>
    switch (cleanLine(typed).runes.length) {
      0 => NameProblem.empty,
      > Profile.maxNameLength => NameProblem.tooLong,
      _ => null,
    };
