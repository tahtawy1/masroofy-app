import 'package:flutter_test/flutter_test.dart';
import 'package:masroofy_app/domain/time/calendar_helpers.dart';

void main() {
  group('CalendarHelpers', () {
    test('detects leap years accurately', () {
      expect(CalendarHelpers.isLeapYear(2024), isTrue);
      expect(CalendarHelpers.isLeapYear(2028), isTrue);
      expect(CalendarHelpers.isLeapYear(2000), isTrue);
      expect(CalendarHelpers.isLeapYear(2100), isFalse);
      expect(CalendarHelpers.isLeapYear(2026), isFalse);
    });

    test('computes daysInMonth and lastDayOfMonth', () {
      expect(CalendarHelpers.daysInMonth(2026, 1), 31);
      expect(CalendarHelpers.daysInMonth(2026, 2), 28);
      expect(CalendarHelpers.daysInMonth(2024, 2), 29);
      expect(CalendarHelpers.daysInMonth(2026, 4), 30);

      expect(CalendarHelpers.lastDayOfMonth(2026, 2), '2026-02-28');
      expect(CalendarHelpers.lastDayOfMonth(2024, 2), '2024-02-29');
      expect(CalendarHelpers.lastDayOfMonth(2026, 4), '2026-04-30');
    });

    test('parses and validates ISO dates', () {
      expect(CalendarHelpers.parseIsoDate('2026-12-07'), (
        year: 2026,
        month: 12,
        day: 7,
      ));
      expect(
        () => CalendarHelpers.parseIsoDate('2026-02-29'),
        throwsFormatException,
      );
      expect(
        () => CalendarHelpers.parseIsoDate('2026/12/07'),
        throwsFormatException,
      );
    });

    test('computes remainingDaysInclusive accurately', () {
      expect(
        CalendarHelpers.remainingDaysInclusive('2026-12-20', '2026-12-20'),
        1,
      );
      expect(
        CalendarHelpers.remainingDaysInclusive('2026-12-15', '2026-12-20'),
        6,
      );
      expect(
        CalendarHelpers.remainingDaysInclusive('2026-12-21', '2026-12-20'),
        0,
      );
    });
  });
}
