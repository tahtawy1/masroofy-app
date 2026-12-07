import 'package:drift/drift.dart';

import '../core/database/app_database.dart';
import '../domain/calculators/cycle_schedule_calculator.dart';
import '../domain/exceptions/domain_exceptions.dart';
import '../domain/models/budget_cycle.dart';
import '../domain/time/calendar_helpers.dart';
import '../domain/time/clock.dart';

/// Concrete repository for `cycles` and centralized cycle reconciliation.
class CycleRepository {
  CycleRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  Stream<BudgetCycle?> watchActiveCycle() {
    return _db.cyclesDao.watchActiveCycle().map(
      (row) => row == null ? null : _toDomain(row),
    );
  }

  Future<BudgetCycle?> getActiveCycle() async {
    final row = await _db.cyclesDao.getActiveCycle();
    return row == null ? null : _toDomain(row);
  }

  Stream<List<BudgetCycle>> watchClosedCycles() {
    return _db.cyclesDao.watchClosedCycles().map(
      (rows) => rows.map(_toDomain).toList(growable: false),
    );
  }

  Future<BudgetCycle?> getCycleById(int id) async {
    final row = await _db.cyclesDao.getCycleById(id);
    return row == null ? null : _toDomain(row);
  }

  Future<bool> hasAnyCycle() {
    return _db.cyclesDao.hasAnyCycle();
  }

  /// Idempotently reconciles expired cycles, skipped months, and the
  /// post-first-cycle no-active-cycle gap inside a single Drift transaction.
  ///
  /// Returns the current active [BudgetCycle], or `null` when onboarding is
  /// needed or when currently in a post-first-cycle no-active-cycle gap.
  Future<BudgetCycle?> reconcileIfNeeded() {
    return _db.transaction(() async {
      final localToday = _clock.localToday();
      final nowMs = _clock.nowUtcMs();

      final activeRow = await _db.cyclesDao.getActiveCycle();
      if (activeRow != null) {
        final active = _toDomain(activeRow);
        if (!CycleScheduleCalculator.isExpired(active, localToday)) {
          return active;
        }

        // Close expired cycle once.
        await _db.cyclesDao.closeCycle(
          cycleId: active.id,
          closedAtUtcMs: nowMs,
          updatedAtUtcMs: nowMs,
        );

        if (CycleScheduleCalculator.isInPostFirstCycleGap(active, localToday)) {
          return null;
        }

        return _createCalendarAlignedActiveCycle(localToday, nowMs);
      }

      // No active cycle currently exists.
      final latestClosedRow = await _db.cyclesDao.getLatestClosedCycle();
      if (latestClosedRow == null) {
        // First launch: no cycles exist yet.
        return null;
      }

      final latestClosed = _toDomain(latestClosedRow);
      if (CycleScheduleCalculator.isInPostFirstCycleGap(
        latestClosed,
        localToday,
      )) {
        return null;
      }

      // Guard against device clock moving backward before latestClosed.endDate.
      if (localToday.compareTo(latestClosed.endDate) <= 0) {
        return null;
      }

      return _createCalendarAlignedActiveCycle(localToday, nowMs);
    });
  }

  /// Creates the first budget cycle during onboarding, optionally recording an
  /// `opening_balance` transaction when [openingBalancePiastres] > 0.
  Future<BudgetCycle> createFirstCycle({
    required String startDate,
    required String endDate,
    int openingBalancePiastres = 0,
  }) {
    return _db.transaction(() async {
      final localToday = _clock.localToday();
      final nowMs = _clock.nowUtcMs();

      CalendarHelpers.parseIsoDate(startDate);
      CalendarHelpers.parseIsoDate(endDate);

      if (startDate.compareTo(localToday) > 0) {
        throw const InvalidTransactionException(
          'First cycle start date cannot be in the future.',
        );
      }
      if (startDate.compareTo(endDate) > 0) {
        throw const InvalidTransactionException(
          'Start date must be earlier than or equal to end date.',
        );
      }
      if (openingBalancePiastres < 0) {
        throw const InvalidTransactionException(
          'Opening balance cannot be negative.',
        );
      }
      if (await _db.cyclesDao.hasAnyCycle()) {
        throw const InvalidTransactionException(
          'First cycle has already been created.',
        );
      }

      final hasOpeningBalance = openingBalancePiastres > 0;
      final cycleId = await _db.cyclesDao.insertCycle(
        CyclesCompanion.insert(
          startDate: startDate,
          endDate: endDate,
          status: CycleStatus.active.dbValue,
          datesLocked: Value(hasOpeningBalance),
          closedAt: const Value(null),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );

      if (hasOpeningBalance) {
        await _db.transactionsDao.insertTransaction(
          TransactionsCompanion.insert(
            cycleId: cycleId,
            type: 'opening_balance',
            amount: openingBalancePiastres,
            categoryId: const Value(null),
            occurrenceId: const Value(null),
            date: startDate,
            note: const Value(null),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );
      }

      await _generateOccurrencesForCycle(
        cycleId: cycleId,
        cycleStartDate: startDate,
        cycleEndDate: endDate,
        isFirstCustomCycle: true,
        nowMs: nowMs,
      );

      final created = await _db.cyclesDao.getCycleById(cycleId);
      return _toDomain(created!);
    });
  }

  /// Updates the first cycle's `start_date` and `end_date` while `dates_locked == false`.
  Future<BudgetCycle> updateFirstCycleDates({
    required int cycleId,
    required String startDate,
    required String endDate,
  }) {
    return _db.transaction(() async {
      final localToday = _clock.localToday();
      final nowMs = _clock.nowUtcMs();

      CalendarHelpers.parseIsoDate(startDate);
      CalendarHelpers.parseIsoDate(endDate);

      final existingRow = await _db.cyclesDao.getCycleById(cycleId);
      if (existingRow == null) {
        throw const NoActiveCycleException('Cycle not found.');
      }
      final existing = _toDomain(existingRow);
      if (existing.isClosed) {
        throw const ClosedCycleException();
      }
      if (existing.datesLocked) {
        throw const LockedCycleDatesException();
      }
      if (startDate.compareTo(localToday) > 0) {
        throw const InvalidTransactionException(
          'First cycle start date cannot be in the future.',
        );
      }
      if (startDate.compareTo(endDate) > 0) {
        throw const InvalidTransactionException(
          'Start date must be earlier than or equal to end date.',
        );
      }

      await _db.cyclesDao.updateCycleDates(
        cycleId: cycleId,
        startDate: startDate,
        endDate: endDate,
        updatedAtUtcMs: nowMs,
      );

      // Keep any pre-generated first-cycle occurrence due_dates aligned with new bounds.
      final occurrences = await _db.fixedExpensesDao.getOccurrencesForCycle(
        cycleId,
      );
      for (final occ in occurrences) {
        final template = await _db.fixedExpensesDao.getTemplateById(
          occ.templateId,
        );
        if (template != null && template.dueDay != null) {
          final updatedDueDate =
              CycleScheduleCalculator.resolveOccurrenceDueDate(
                dueDay: template.dueDay,
                cycleStartDate: startDate,
                cycleEndDate: endDate,
                isFirstCustomCycle: true,
              );
          await _db.fixedExpensesDao.updateOccurrenceById(
            occ.id,
            FixedOccurrencesCompanion(
              dueDate: Value(updatedDueDate),
              updatedAt: Value(nowMs),
            ),
          );
        }
      }

      final updated = await _db.cyclesDao.getCycleById(cycleId);
      return _toDomain(updated!);
    });
  }

  Future<BudgetCycle> _createCalendarAlignedActiveCycle(
    String localToday,
    int nowMs,
  ) async {
    final bounds = CycleScheduleCalculator.calendarMonthBounds(localToday);
    final cycleId = await _db.cyclesDao.insertCycle(
      CyclesCompanion.insert(
        startDate: bounds.startDate,
        endDate: bounds.endDate,
        status: CycleStatus.active.dbValue,
        datesLocked: const Value(false),
        closedAt: const Value(null),
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
    );

    await _generateOccurrencesForCycle(
      cycleId: cycleId,
      cycleStartDate: bounds.startDate,
      cycleEndDate: bounds.endDate,
      isFirstCustomCycle: false,
      nowMs: nowMs,
    );

    final created = await _db.cyclesDao.getCycleById(cycleId);
    return _toDomain(created!);
  }

  Future<void> _generateOccurrencesForCycle({
    required int cycleId,
    required String cycleStartDate,
    required String cycleEndDate,
    required bool isFirstCustomCycle,
    required int nowMs,
  }) async {
    final activeTemplates = await _db.fixedExpensesDao.getActiveTemplates();
    for (final template in activeTemplates) {
      final dueDate = CycleScheduleCalculator.resolveOccurrenceDueDate(
        dueDay: template.dueDay,
        cycleStartDate: cycleStartDate,
        cycleEndDate: cycleEndDate,
        isFirstCustomCycle: isFirstCustomCycle,
      );
      await _db.fixedExpensesDao.insertOccurrence(
        FixedOccurrencesCompanion.insert(
          cycleId: cycleId,
          templateId: template.id,
          categoryId: template.categoryId,
          nameSnapshot: template.name,
          expectedAmount: template.defaultAmount,
          dueDate: Value(dueDate),
          status: const Value('pending'),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
    }
  }

  static BudgetCycle _toDomain(Cycle row) {
    return BudgetCycle(
      id: row.id,
      startDate: row.startDate,
      endDate: row.endDate,
      status: CycleStatus.fromDb(row.status),
      datesLocked: row.datesLocked,
      closedAt: row.closedAt,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}
