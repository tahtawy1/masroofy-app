import 'package:flutter_test/flutter_test.dart';
import 'package:masroofy_app/domain/calculators/cycle_schedule_calculator.dart';
import 'package:masroofy_app/domain/models/budget_cycle.dart';

void main() {
  group('CycleScheduleCalculator', () {
    test('detects expiration at 00:00 on day after inclusive endDate', () {
      const cycle = BudgetCycle(
        id: 1,
        startDate: '2026-12-15',
        endDate: '2026-12-20',
        status: CycleStatus.active,
        datesLocked: false,
        closedAt: null,
        createdAt: 0,
        updatedAt: 0,
      );

      expect(CycleScheduleCalculator.isExpired(cycle, '2026-12-20'), isFalse);
      expect(CycleScheduleCalculator.isExpired(cycle, '2026-12-21'), isTrue);
    });

    test('detects post-first-cycle no-active-cycle gap', () {
      const earlyCycle = BudgetCycle(
        id: 1,
        startDate: '2026-12-15',
        endDate: '2026-12-20',
        status: CycleStatus.closed,
        datesLocked: false,
        closedAt: 1000,
        createdAt: 0,
        updatedAt: 0,
      );

      expect(
        CycleScheduleCalculator.isInPostFirstCycleGap(earlyCycle, '2026-12-25'),
        isTrue,
      );
      expect(
        CycleScheduleCalculator.isInPostFirstCycleGap(earlyCycle, '2026-12-31'),
        isTrue,
      );
      expect(
        CycleScheduleCalculator.isInPostFirstCycleGap(earlyCycle, '2027-01-01'),
        isFalse,
      );
    });

    test('computes calendarMonthBounds including leap-year February', () {
      expect(CycleScheduleCalculator.calendarMonthBounds('2026-02-14'), (
        startDate: '2026-02-01',
        endDate: '2026-02-28',
      ));
      expect(CycleScheduleCalculator.calendarMonthBounds('2024-02-14'), (
        startDate: '2024-02-01',
        endDate: '2024-02-29',
      ));
    });

    test(
      'resolves due_day with month-end clamping and custom first-cycle fallback',
      () {
        // Standard calendar-aligned cycle clamping
        expect(
          CycleScheduleCalculator.resolveOccurrenceDueDate(
            dueDay: 31,
            cycleStartDate: '2026-02-01',
            cycleEndDate: '2026-02-28',
            isFirstCustomCycle: false,
          ),
          '2026-02-28',
        );
        expect(
          CycleScheduleCalculator.resolveOccurrenceDueDate(
            dueDay: 31,
            cycleStartDate: '2024-02-01',
            cycleEndDate: '2024-02-29',
            isFirstCustomCycle: false,
          ),
          '2024-02-29',
        );

        // Custom first cycle: inside range stays as-is; outside range falls back to endDate
        expect(
          CycleScheduleCalculator.resolveOccurrenceDueDate(
            dueDay: 18,
            cycleStartDate: '2026-12-15',
            cycleEndDate: '2026-12-20',
            isFirstCustomCycle: true,
          ),
          '2026-12-18',
        );
        expect(
          CycleScheduleCalculator.resolveOccurrenceDueDate(
            dueDay: 5,
            cycleStartDate: '2026-12-15',
            cycleEndDate: '2026-12-20',
            isFirstCustomCycle: true,
          ),
          '2026-12-20',
        );
        expect(
          CycleScheduleCalculator.resolveOccurrenceDueDate(
            dueDay: 28,
            cycleStartDate: '2026-12-15',
            cycleEndDate: '2026-12-20',
            isFirstCustomCycle: true,
          ),
          '2026-12-20',
        );
      },
    );
  });
}
