import 'dart:async';

import 'package:drift/drift.dart';

import '../core/database/app_database.dart';
import '../domain/exceptions/domain_exceptions.dart';
import '../domain/models/budget_cycle.dart';
import '../domain/models/category.dart';
import '../domain/models/fixed_occurrence.dart';
import '../domain/models/fixed_template.dart';
import '../domain/models/money_transaction.dart';
import '../domain/time/calendar_helpers.dart';
import '../domain/time/clock.dart';
import 'cycle_repository.dart';

/// Concrete repository for `fixed_templates`, `fixed_occurrences`, and
/// `fixed_payment` transactions.
class FixedExpenseRepository {
  FixedExpenseRepository(this._db, this._cycleRepository, this._clock);

  final AppDatabase _db;
  final CycleRepository _cycleRepository;
  final Clock _clock;

  // ---------------------------------------------------------------------------
  // Templates
  // ---------------------------------------------------------------------------

  Stream<List<FixedTemplate>> watchTemplates() {
    return _db.fixedExpensesDao.watchTemplates().map(
      (rows) => rows.map(_templateToDomain).toList(growable: false),
    );
  }

  Future<FixedTemplate?> getTemplateById(int id) async {
    final row = await _db.fixedExpensesDao.getTemplateById(id);
    return row == null ? null : _templateToDomain(row);
  }

  /// Creates a fixed expense template. Never generates an occurrence in an
  /// already-active cycle (no retroactive generation).
  Future<FixedTemplate> createTemplate({
    required String name,
    required int defaultAmount,
    required int categoryId,
    int? dueDay,
    bool isActive = true,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const InvalidTransactionException('Template name cannot be empty.');
    }
    if (defaultAmount <= 0) {
      throw const InvalidTransactionException(
        'Default amount must be greater than zero.',
      );
    }
    if (dueDay != null && (dueDay < 1 || dueDay > 31)) {
      throw const InvalidTransactionException(
        'Due day must be between 1 and 31.',
      );
    }
    final category = await _db.categoriesDao.getCategoryById(categoryId);
    if (category == null || category.kind != CategoryKind.expense.dbValue) {
      throw const InvalidTransactionException(
        'Fixed template must reference an expense category.',
      );
    }

    final nowMs = _clock.nowUtcMs();
    final id = await _db.fixedExpensesDao.insertTemplate(
      FixedTemplatesCompanion.insert(
        name: trimmed,
        defaultAmount: defaultAmount,
        categoryId: categoryId,
        dueDay: Value(dueDay),
        isActive: Value(isActive),
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
    );
    final created = await _db.fixedExpensesDao.getTemplateById(id);
    return _templateToDomain(created!);
  }

  /// Updates a fixed expense template without modifying existing occurrences
  /// and without generating retroactive occurrences in the current cycle.
  Future<FixedTemplate> updateTemplate({
    required int id,
    required String name,
    required int defaultAmount,
    required int categoryId,
    int? dueDay,
    required bool isActive,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const InvalidTransactionException('Template name cannot be empty.');
    }
    if (defaultAmount <= 0) {
      throw const InvalidTransactionException(
        'Default amount must be greater than zero.',
      );
    }
    if (dueDay != null && (dueDay < 1 || dueDay > 31)) {
      throw const InvalidTransactionException(
        'Due day must be between 1 and 31.',
      );
    }

    final existing = await _db.fixedExpensesDao.getTemplateById(id);
    if (existing == null) {
      throw const InvalidTransactionException('Fixed template not found.');
    }
    final category = await _db.categoriesDao.getCategoryById(categoryId);
    if (category == null || category.kind != CategoryKind.expense.dbValue) {
      throw const InvalidTransactionException(
        'Fixed template must reference an expense category.',
      );
    }

    final nowMs = _clock.nowUtcMs();
    await _db.fixedExpensesDao.updateTemplateById(
      id,
      FixedTemplatesCompanion(
        name: Value(trimmed),
        defaultAmount: Value(defaultAmount),
        categoryId: Value(categoryId),
        dueDay: Value(dueDay),
        isActive: Value(isActive),
        updatedAt: Value(nowMs),
      ),
    );
    final updated = await _db.fixedExpensesDao.getTemplateById(id);
    return _templateToDomain(updated!);
  }

  Future<FixedTemplate> setTemplateActive(
    int id, {
    required bool isActive,
  }) async {
    final existing = await _db.fixedExpensesDao.getTemplateById(id);
    if (existing == null) {
      throw const InvalidTransactionException('Fixed template not found.');
    }
    final nowMs = _clock.nowUtcMs();
    await _db.fixedExpensesDao.updateTemplateById(
      id,
      FixedTemplatesCompanion(
        isActive: Value(isActive),
        updatedAt: Value(nowMs),
      ),
    );
    final updated = await _db.fixedExpensesDao.getTemplateById(id);
    return _templateToDomain(updated!);
  }

  Future<void> deleteTemplateIfUnused(int id) async {
    await _db.transaction(() async {
      final existing = await _db.fixedExpensesDao.getTemplateById(id);
      if (existing == null) {
        throw const InvalidTransactionException('Fixed template not found.');
      }
      final hasOccurrences = await _db.fixedExpensesDao
          .hasTemplateGeneratedOccurrences(id);
      if (hasOccurrences) {
        throw const ReferencedEntityException(
          'Template cannot be deleted after generating occurrences; disable it instead.',
        );
      }
      await _db.fixedExpensesDao.deleteTemplateById(id);
    });
  }

  // ---------------------------------------------------------------------------
  // Occurrences & Payments
  // ---------------------------------------------------------------------------

  Stream<List<FixedOccurrenceWithPaid>> watchOccurrencesWithPaid(int cycleId) {
    final occStream = _db.fixedExpensesDao.watchOccurrencesForCycle(cycleId);
    final payStream = _db.fixedExpensesDao.watchFixedPaymentsForCycle(cycleId);

    return _combineLatest2(occStream, payStream, (
      List<FixedOccurrenceRow> occRows,
      List<TransactionRow> paymentRows,
    ) {
      final paidByOccurrence = <int, int>{};
      for (final p in paymentRows) {
        final occId = p.occurrenceId;
        if (occId != null) {
          paidByOccurrence[occId] = (paidByOccurrence[occId] ?? 0) + p.amount;
        }
      }
      return occRows
          .map(
            (row) => FixedOccurrenceWithPaid(
              occurrence: _occurrenceToDomain(row),
              paidAmount: paidByOccurrence[row.id] ?? 0,
            ),
          )
          .toList(growable: false);
    });
  }

  Future<MoneyTransaction> recordPayment({
    required int occurrenceId,
    required int amount,
    required String date,
    String? note,
  }) async {
    final activeCycle = await _cycleRepository.reconcileIfNeeded();
    if (activeCycle == null) {
      throw const NoActiveCycleException();
    }

    return _db.transaction(() async {
      if (amount <= 0) {
        throw const InvalidTransactionException(
          'Payment amount must be greater than zero.',
        );
      }
      final occurrence = await _db.fixedExpensesDao.getOccurrenceById(
        occurrenceId,
      );
      if (occurrence == null) {
        throw const InvalidTransactionException('Fixed occurrence not found.');
      }
      if (occurrence.cycleId != activeCycle.id) {
        throw const ClosedCycleException();
      }
      if (occurrence.status == OccurrenceStatus.skipped.dbValue) {
        throw const InvalidTransactionException(
          'Cannot pay a skipped fixed expense; un-skip it first.',
        );
      }

      _validateDateBounds(
        date: date,
        cycleStartDate: activeCycle.startDate,
        cycleEndDate: activeCycle.endDate,
        localToday: _clock.localToday(),
      );

      final nowMs = _clock.nowUtcMs();
      final paymentId = await _db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          cycleId: activeCycle.id,
          type: TransactionType.fixedPayment.dbValue,
          amount: amount,
          categoryId: const Value(null),
          occurrenceId: Value(occurrenceId),
          date: date,
          note: Value(_normalizeNote(note)),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );

      await _syncOccurrenceStatus(
        occurrenceId: occurrenceId,
        expectedAmount: occurrence.expectedAmount,
        currentStatus: occurrence.status,
        nowMs: nowMs,
      );
      await _db.cyclesDao.markDatesLocked(
        cycleId: activeCycle.id,
        updatedAtUtcMs: nowMs,
      );

      final created = await _db.transactionsDao.getTransactionById(paymentId);
      return _txToDomain(created!);
    });
  }

  Future<MoneyTransaction> updatePayment({
    required int paymentId,
    required int amount,
    required String date,
    String? note,
  }) async {
    await _cycleRepository.reconcileIfNeeded();
    return _db.transaction(() async {
      if (amount <= 0) {
        throw const InvalidTransactionException(
          'Payment amount must be greater than zero.',
        );
      }

      final existing = await _db.transactionsDao.getTransactionById(paymentId);
      if (existing == null ||
          existing.type != TransactionType.fixedPayment.dbValue ||
          existing.occurrenceId == null) {
        throw const InvalidTransactionException('Fixed payment not found.');
      }

      final cycleRow = await _db.cyclesDao.getCycleById(existing.cycleId);
      if (cycleRow == null || cycleRow.status != CycleStatus.active.dbValue) {
        throw const ClosedCycleException();
      }

      _validateDateBounds(
        date: date,
        cycleStartDate: cycleRow.startDate,
        cycleEndDate: cycleRow.endDate,
        localToday: _clock.localToday(),
      );

      final nowMs = _clock.nowUtcMs();
      await _db.transactionsDao.updateTransactionById(
        paymentId,
        TransactionsCompanion(
          amount: Value(amount),
          date: Value(date),
          note: Value(_normalizeNote(note)),
          updatedAt: Value(nowMs),
        ),
      );

      final occurrence = await _db.fixedExpensesDao.getOccurrenceById(
        existing.occurrenceId!,
      );
      if (occurrence != null) {
        await _syncOccurrenceStatus(
          occurrenceId: occurrence.id,
          expectedAmount: occurrence.expectedAmount,
          currentStatus: occurrence.status,
          nowMs: nowMs,
        );
      }

      final updated = await _db.transactionsDao.getTransactionById(paymentId);
      return _txToDomain(updated!);
    });
  }

  Future<void> deletePayment(int paymentId) async {
    await _cycleRepository.reconcileIfNeeded();
    await _db.transaction(() async {
      final existing = await _db.transactionsDao.getTransactionById(paymentId);
      if (existing == null ||
          existing.type != TransactionType.fixedPayment.dbValue ||
          existing.occurrenceId == null) {
        throw const InvalidTransactionException('Fixed payment not found.');
      }

      final cycleRow = await _db.cyclesDao.getCycleById(existing.cycleId);
      if (cycleRow == null || cycleRow.status != CycleStatus.active.dbValue) {
        throw const ClosedCycleException();
      }

      final nowMs = _clock.nowUtcMs();
      await _db.transactionsDao.deleteTransactionById(paymentId);

      final occurrence = await _db.fixedExpensesDao.getOccurrenceById(
        existing.occurrenceId!,
      );
      if (occurrence != null) {
        await _syncOccurrenceStatus(
          occurrenceId: occurrence.id,
          expectedAmount: occurrence.expectedAmount,
          currentStatus: occurrence.status,
          nowMs: nowMs,
        );
      }
    });
  }

  Future<FixedOccurrence> skipOccurrence(int occurrenceId) async {
    final activeCycle = await _cycleRepository.reconcileIfNeeded();
    if (activeCycle == null) {
      throw const NoActiveCycleException();
    }
    return _db.transaction(() async {
      final occurrence = await _db.fixedExpensesDao.getOccurrenceById(
        occurrenceId,
      );
      if (occurrence == null) {
        throw const InvalidTransactionException('Fixed occurrence not found.');
      }
      if (occurrence.cycleId != activeCycle.id) {
        throw const ClosedCycleException();
      }

      final nowMs = _clock.nowUtcMs();
      await _db.fixedExpensesDao.updateOccurrenceById(
        occurrenceId,
        FixedOccurrencesCompanion(
          status: Value(OccurrenceStatus.skipped.dbValue),
          updatedAt: Value(nowMs),
        ),
      );
      final updated = await _db.fixedExpensesDao.getOccurrenceById(
        occurrenceId,
      );
      return _occurrenceToDomain(updated!);
    });
  }

  Future<FixedOccurrence> unskipOccurrence(int occurrenceId) async {
    final activeCycle = await _cycleRepository.reconcileIfNeeded();
    if (activeCycle == null) {
      throw const NoActiveCycleException();
    }
    return _db.transaction(() async {
      final occurrence = await _db.fixedExpensesDao.getOccurrenceById(
        occurrenceId,
      );
      if (occurrence == null) {
        throw const InvalidTransactionException('Fixed occurrence not found.');
      }
      if (occurrence.cycleId != activeCycle.id) {
        throw const ClosedCycleException();
      }

      final nowMs = _clock.nowUtcMs();
      final paid = await _db.fixedExpensesDao.sumPaymentsForOccurrence(
        occurrenceId,
      );
      final restoredStatus = paid >= occurrence.expectedAmount
          ? OccurrenceStatus.paid.dbValue
          : OccurrenceStatus.pending.dbValue;

      await _db.fixedExpensesDao.updateOccurrenceById(
        occurrenceId,
        FixedOccurrencesCompanion(
          status: Value(restoredStatus),
          updatedAt: Value(nowMs),
        ),
      );
      final updated = await _db.fixedExpensesDao.getOccurrenceById(
        occurrenceId,
      );
      return _occurrenceToDomain(updated!);
    });
  }

  Future<void> _syncOccurrenceStatus({
    required int occurrenceId,
    required int expectedAmount,
    required String currentStatus,
    required int nowMs,
  }) async {
    if (currentStatus == OccurrenceStatus.skipped.dbValue) return;
    final paid = await _db.fixedExpensesDao.sumPaymentsForOccurrence(
      occurrenceId,
    );
    final nextStatus = paid >= expectedAmount
        ? OccurrenceStatus.paid.dbValue
        : OccurrenceStatus.pending.dbValue;
    if (nextStatus != currentStatus) {
      await _db.fixedExpensesDao.updateOccurrenceById(
        occurrenceId,
        FixedOccurrencesCompanion(
          status: Value(nextStatus),
          updatedAt: Value(nowMs),
        ),
      );
    }
  }

  static void _validateDateBounds({
    required String date,
    required String cycleStartDate,
    required String cycleEndDate,
    required String localToday,
  }) {
    CalendarHelpers.parseIsoDate(date);
    final maxAllowedDate = cycleEndDate.compareTo(localToday) <= 0
        ? cycleEndDate
        : localToday;
    if (date.compareTo(cycleStartDate) < 0 ||
        date.compareTo(maxAllowedDate) > 0) {
      throw const InvalidTransactionException(
        'Payment date must be within the active cycle and not in the future.',
      );
    }
  }

  static String? _normalizeNote(String? note) {
    final trimmed = note?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static FixedTemplate _templateToDomain(FixedTemplateRow row) {
    return FixedTemplate(
      id: row.id,
      name: row.name,
      defaultAmount: row.defaultAmount,
      categoryId: row.categoryId,
      dueDay: row.dueDay,
      isActive: row.isActive,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  static FixedOccurrence _occurrenceToDomain(FixedOccurrenceRow row) {
    return FixedOccurrence(
      id: row.id,
      cycleId: row.cycleId,
      templateId: row.templateId,
      categoryId: row.categoryId,
      nameSnapshot: row.nameSnapshot,
      expectedAmount: row.expectedAmount,
      dueDate: row.dueDate,
      status: OccurrenceStatus.fromDb(row.status),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  static MoneyTransaction _txToDomain(TransactionRow row) {
    return MoneyTransaction(
      id: row.id,
      cycleId: row.cycleId,
      type: TransactionType.fromDb(row.type),
      amount: row.amount,
      categoryId: row.categoryId,
      occurrenceId: row.occurrenceId,
      date: row.date,
      note: row.note,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  static Stream<R> _combineLatest2<A, B, R>(
    Stream<A> streamA,
    Stream<B> streamB,
    R Function(A a, B b) combiner,
  ) {
    late StreamController<R> controller;
    StreamSubscription<A>? subA;
    StreamSubscription<B>? subB;
    A? lastA;
    B? lastB;
    var hasA = false;
    var hasB = false;

    void emitIfReady() {
      if (hasA && hasB && !controller.isClosed) {
        controller.add(combiner(lastA as A, lastB as B));
      }
    }

    controller = StreamController<R>(
      onListen: () {
        subA = streamA.listen((a) {
          lastA = a;
          hasA = true;
          emitIfReady();
        }, onError: controller.addError);
        subB = streamB.listen((b) {
          lastB = b;
          hasB = true;
          emitIfReady();
        }, onError: controller.addError);
      },
      onCancel: () async {
        await subA?.cancel();
        await subB?.cancel();
      },
    );
    return controller.stream;
  }
}
