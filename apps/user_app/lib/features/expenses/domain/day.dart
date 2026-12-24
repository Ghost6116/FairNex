import 'package:flutter/foundation.dart';

/// A day in the calendar, without a time and without a time zone. So the day that somebody chose is the same
/// day for everybody in the group.
@immutable
class Day implements Comparable<Day> {
  /// Throws an [ArgumentError] when there is no such day between [first] and [last].
  Day(int year, int month, int day) : _date = DateTime.utc(year, month, day) {
    if (_date.year != year ||
        _date.month != month ||
        _date.day != day ||
        year < _firstYear ||
        year > _lastYear) {
      throw ArgumentError('There is no day $year-$month-$day');
    }
  }

  /// The day on which [time] lies, in the time zone that [time] has.
  Day.of(DateTime time) : this(time.year, time.month, time.day);

  /// The day that it is now, where this device is.
  Day.today() : this.of(DateTime.now());

  /// Reads the form `2026-12-23`. Null when [text] is something else, or no day that an expense can have.
  static Day? tryParse(String text) {
    final match = _form.firstMatch(text);
    if (match == null) return null;
    final [year, month, day] = [
      for (var i = 1; i <= 3; i++) int.parse(match[i]!),
    ];
    try {
      return Day(year, month, day);
    } on ArgumentError {
      return null;
    }
  }

  /// The first and the last day that the server accepts, for the calendar in a form.
  static final first = Day(_firstYear, 1, 1);
  static final last = Day(_lastYear, 12, 31);

  static const _firstYear = 1900;
  static const _lastYear = 2199;
  static final _form = RegExp(r'^([0-9]{4})-([0-9]{2})-([0-9]{2})$');

  final DateTime _date;

  /// Midnight of this day in UTC, for formats and calendars. Never turn it into a local time: that can be
  /// the day before.
  DateTime get asUtc => _date;

  @override
  int compareTo(Day other) => _date.compareTo(other._date);

  @override
  bool operator ==(Object other) => other is Day && other._date == _date;

  @override
  int get hashCode => _date.hashCode;

  /// The form of the database: `2026-12-23`.
  @override
  String toString() => _date.toIso8601String().substring(0, 10);
}
