import '../../domain/time/calendar_helpers.dart';
import '../../domain/time/clock.dart';

/// Production [Clock] backed by the device's system clock.
///
/// This is the only place in the application that reads `DateTime.now()`.
final class SystemClock implements Clock {
  const SystemClock();

  @override
  String localToday() {
    final now = DateTime.now();
    return CalendarHelpers.formatIsoDate(now.year, now.month, now.day);
  }

  @override
  int nowUtcMs() => DateTime.now().toUtc().millisecondsSinceEpoch;
}
