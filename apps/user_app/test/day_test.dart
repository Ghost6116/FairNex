import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/features/expenses/domain/day.dart';

void main() {
  test('a day has the form of the database', () {
    expect('${Day(2026, 2, 3)}', '2026-02-03');
    expect(Day.tryParse('2026-02-03'), Day(2026, 2, 3));
    expect(Day(2026, 2, 3).asUtc, DateTime.utc(2026, 2, 3));
  });

  test('days that do not exist, or that the server does not take', () {
    for (final wrong in [
      '2026-02-29', '2026-13-01', '2026-00-10', '2026-1-1', //
      '1899-12-31', '2200-01-01', '2026-02-03T10:00', 'today', '',
    ]) {
      expect(Day.tryParse(wrong), isNull, reason: wrong);
    }
    expect(Day.tryParse('2028-02-29'), Day(2028, 2, 29));
    expect('${Day.first} ${Day.last}', '1900-01-01 2199-12-31');
    expect(() => Day(2026, 2, 30), throwsArgumentError);
  });

  test('a time is the day of its own time zone', () {
    expect(Day.of(DateTime(2026, 12, 23, 0, 1)), Day(2026, 12, 23));
    expect(Day.of(DateTime(2026, 12, 23, 23, 59)), Day(2026, 12, 23));
    expect(Day.of(DateTime.utc(2026, 12, 23, 23, 59)), Day(2026, 12, 23));
  });

  test('days can be put in order', () {
    expect([Day(2027, 1, 1), Day(2026, 12, 31), Day(2026, 2, 3)]..sort(), [
      Day(2026, 2, 3),
      Day(2026, 12, 31),
      Day(2027, 1, 1),
    ]);
  });
}
