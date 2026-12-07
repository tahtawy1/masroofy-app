/// Pure Dart calendar helpers for `'YYYY-MM-DD'` local date operations.
abstract final class CalendarHelpers {
  static final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// Returns `true` if [year] is a Gregorian leap year.
  static bool isLeapYear(int year) {
    if (year % 400 == 0) return true;
    if (year % 100 == 0) return false;
    return year % 4 == 0;
  }

  /// Returns the number of days in [month] (`1..12`) for [year].
  static int daysInMonth(int year, int month) {
    if (month < 1 || month > 12) {
      throw RangeError.range(month, 1, 12, 'month');
    }
    return switch (month) {
      1 || 3 || 5 || 7 || 8 || 10 || 12 => 31,
      4 || 6 || 9 || 11 => 30,
      2 => isLeapYear(year) ? 29 : 28,
      _ => throw RangeError.range(month, 1, 12, 'month'),
    };
  }

  /// Formats [year], [month], [day] as `'YYYY-MM-DD'`.
  static String formatIsoDate(int year, int month, int day) {
    final maxDay = daysInMonth(year, month);
    if (day < 1 || day > maxDay) {
      throw RangeError.range(day, 1, maxDay, 'day');
    }
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Parses an ISO-8601 date-only string (`YYYY-MM-DD`) into `(year, month, day)`.
  ///
  /// Throws [FormatException] if the string is not a valid calendar date.
  static ({int year, int month, int day}) parseIsoDate(String isoDate) {
    final match = _isoDatePattern.firstMatch(isoDate);
    if (match == null) {
      throw FormatException('Invalid ISO date format: $isoDate');
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);

    if (month < 1 || month > 12) {
      throw FormatException('Invalid month in ISO date: $isoDate');
    }
    final maxDay = daysInMonth(year, month);
    if (day < 1 || day > maxDay) {
      throw FormatException('Invalid day in ISO date: $isoDate');
    }
    return (year: year, month: month, day: day);
  }

  /// Returns `'YYYY-MM-DD'` for the last day of [month] in [year].
  static String lastDayOfMonth(int year, int month) {
    return formatIsoDate(year, month, daysInMonth(year, month));
  }

  /// Returns the number of calendar days remaining in the cycle from [todayIso]
  /// through [endDateIso], inclusive of today.
  ///
  /// Returns `0` or a negative value if [todayIso] is after [endDateIso].
  static int remainingDaysInclusive(String todayIso, String endDateIso) {
    final today = parseIsoDate(todayIso);
    final end = parseIsoDate(endDateIso);
    final todayUtc = DateTime.utc(today.year, today.month, today.day);
    final endUtc = DateTime.utc(end.year, end.month, end.day);
    return endUtc.difference(todayUtc).inDays + 1;
  }
}
