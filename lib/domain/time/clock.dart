/// Abstraction for reading local calendar dates and UTC timestamps.
///
/// Production code uses `SystemClock` (`core/time/system_clock.dart`), while
/// tests inject a deterministic fake clock.
abstract interface class Clock {
  /// Returns the current local calendar date as an ISO-8601 date-only string (`YYYY-MM-DD`).
  String localToday();

  /// Returns the current UTC instant in epoch milliseconds.
  int nowUtcMs();
}
