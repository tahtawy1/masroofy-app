import 'package:flutter_test/flutter_test.dart';
import 'package:masroofy_app/core/di/service_locator.dart';
import 'package:masroofy_app/core/time/system_clock.dart';
import 'package:masroofy_app/domain/time/clock.dart';

final class _FakeClock implements Clock {
  const _FakeClock();

  @override
  String localToday() => '2026-12-07';

  @override
  int nowUtcMs() => 1796601600000;
}

void main() {
  test(
    'configureDependencies registers SystemClock by default and allows override',
    () async {
      await configureDependencies();
      expect(serviceLocator<Clock>(), isA<SystemClock>());

      await configureDependencies(clock: const _FakeClock());
      expect(serviceLocator<Clock>().localToday(), '2026-12-07');
    },
  );
}
