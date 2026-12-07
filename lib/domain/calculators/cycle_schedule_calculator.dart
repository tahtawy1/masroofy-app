import 'dart:math' as math;

import '../models/budget_cycle.dart';
import '../time/calendar_helpers.dart';

/// Pure Dart schedule rules for budget cycle expiration, calendar-month
/// alignment, skipped months, post-first-cycle gaps, and occurrence due dates.
abstract final class CycleScheduleCalculator {
  /// Returns `true` when [cycle] has expired at `00:00` local time on the day
  /// immediately following its inclusive `endDate`.
  static bool isExpired(BudgetCycle cycle, String localToday) {
    return localToday.compareTo(cycle.endDate) > 0;
  }

  /// Returns `true` when [expiredCycle] ended early in its calendar month and
  /// [localToday] is still within that same calendar month, meaning `0` active
  /// cycles exist until the 1st of the next calendar month.
  static bool isInPostFirstCycleGap(
    BudgetCycle expiredCycle,
    String localToday,
  ) {
    final endParsed = CalendarHelpers.parseIsoDate(expiredCycle.endDate);
    final todayParsed = CalendarHelpers.parseIsoDate(localToday);
    if (endParsed.year != todayParsed.year ||
        endParsed.month != todayParsed.month) {
      return false;
    }
    final monthEnd = CalendarHelpers.lastDayOfMonth(
      endParsed.year,
      endParsed.month,
    );
    return expiredCycle.endDate.compareTo(monthEnd) < 0;
  }

  /// Returns the full calendar-month bounds (`YYYY-MM-01` to month-end) for [localToday].
  static ({String startDate, String endDate}) calendarMonthBounds(
    String localToday,
  ) {
    final parsed = CalendarHelpers.parseIsoDate(localToday);
    final startDate = CalendarHelpers.formatIsoDate(
      parsed.year,
      parsed.month,
      1,
    );
    final endDate = CalendarHelpers.lastDayOfMonth(parsed.year, parsed.month);
    return (startDate: startDate, endDate: endDate);
  }

  /// Resolves an occurrence's `due_date` independently for its cycle from the
  /// template's [dueDay] (`1..31`), without modifying the template's `dueDay`.
  static String? resolveOccurrenceDueDate({
    required int? dueDay,
    required String cycleStartDate,
    required String cycleEndDate,
    required bool isFirstCustomCycle,
  }) {
    if (dueDay == null) return null;

    final startParsed = CalendarHelpers.parseIsoDate(cycleStartDate);
    final maxDay = CalendarHelpers.daysInMonth(
      startParsed.year,
      startParsed.month,
    );
    final clampedDay = math.min(dueDay, maxDay);
    final candidate = CalendarHelpers.formatIsoDate(
      startParsed.year,
      startParsed.month,
      clampedDay,
    );

    if (isFirstCustomCycle &&
        (candidate.compareTo(cycleStartDate) < 0 ||
            candidate.compareTo(cycleEndDate) > 0)) {
      return cycleEndDate;
    }
    return candidate;
  }
}
