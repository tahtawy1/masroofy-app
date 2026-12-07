import 'package:drift/drift.dart';

import '../core/database/app_database.dart';
import '../domain/exceptions/domain_exceptions.dart';
import '../domain/models/budget_cycle.dart';
import '../domain/models/category.dart';
import '../domain/models/money_transaction.dart';
import '../domain/time/calendar_helpers.dart';
import '../domain/time/clock.dart';
import 'cycle_repository.dart';

/// Concrete repository for `opening_balance`, `income`, `carried_balance`,
/// and `variable_expense` transactions.
class TransactionRepository {
  TransactionRepository(this._db, this._cycleRepository, this._clock);

  final AppDatabase _db;
  final CycleRepository _cycleRepository;
  final Clock _clock;

  Stream<List<MoneyTransaction>> watchTransactionsForCycle(int cycleId) {
    return _db.transactionsDao
        .watchTransactionsForCycle(cycleId)
        .map((rows) => rows.map(_toDomain).toList(growable: false));
  }

  Future<MoneyTransaction?> getTransactionById(int id) async {
    final row = await _db.transactionsDao.getTransactionById(id);
    return row == null ? null : _toDomain(row);
  }

  Future<MoneyTransaction> addIncome({
    required int amount,
    required int categoryId,
    required String date,
    String? note,
  }) {
    return _insertStandardTransaction(
      type: TransactionType.income,
      expectedCategoryKind: CategoryKind.incomeSource,
      amount: amount,
      categoryId: categoryId,
      date: date,
      note: note,
    );
  }

  Future<MoneyTransaction> addVariableExpense({
    required int amount,
    required int categoryId,
    required String date,
    String? note,
  }) {
    return _insertStandardTransaction(
      type: TransactionType.variableExpense,
      expectedCategoryKind: CategoryKind.expense,
      amount: amount,
      categoryId: categoryId,
      date: date,
      note: note,
    );
  }

  Future<MoneyTransaction> addCarriedBalance({
    required int amount,
    required String date,
    String? note,
  }) {
    return _insertStandardTransaction(
      type: TransactionType.carriedBalance,
      expectedCategoryKind: null,
      amount: amount,
      categoryId: null,
      date: date,
      note: note,
    );
  }

  /// Records an initial `opening_balance` in the active first cycle.
  ///
  /// Returns `null` when [amount] is `0` (zero is treated as no transaction row
  /// and does not lock first-cycle dates). Enforces the first-cycle-only
  /// restriction and single-opening-balance constraint.
  Future<MoneyTransaction?> addOpeningBalance({
    required int amount,
    required String date,
    String? note,
  }) async {
    final activeCycle = await _cycleRepository.reconcileIfNeeded();
    if (activeCycle == null) {
      throw const NoActiveCycleException();
    }

    return _db.transaction(() async {
      if (amount < 0) {
        throw const InvalidTransactionException(
          'Opening balance cannot be negative.',
        );
      }

      // First-cycle-only restriction: no closed cycles may exist.
      final latestClosed = await _db.cyclesDao.getLatestClosedCycle();
      if (latestClosed != null) {
        throw const InvalidTransactionException(
          'Opening balance can only be recorded in the first cycle.',
        );
      }

      if (amount == 0) {
        return null;
      }

      final existingTxs = await _db.transactionsDao
          .watchTransactionsForCycle(activeCycle.id)
          .first;
      if (existingTxs.any(
        (t) => t.type == TransactionType.openingBalance.dbValue,
      )) {
        throw const InvalidTransactionException(
          'Opening balance already exists.',
        );
      }

      final localToday = _clock.localToday();
      _validateDateBounds(
        date: date,
        cycleStartDate: activeCycle.startDate,
        cycleEndDate: activeCycle.endDate,
        localToday: localToday,
      );

      final nowMs = _clock.nowUtcMs();
      final id = await _db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          cycleId: activeCycle.id,
          type: TransactionType.openingBalance.dbValue,
          amount: amount,
          categoryId: const Value(null),
          occurrenceId: const Value(null),
          date: date,
          note: Value(_normalizeNote(note)),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );

      await _db.cyclesDao.markDatesLocked(
        cycleId: activeCycle.id,
        updatedAtUtcMs: nowMs,
      );

      final created = await _db.transactionsDao.getTransactionById(id);
      return _toDomain(created!);
    });
  }

  Future<MoneyTransaction?> updateTransaction({
    required int id,
    required int amount,
    int? categoryId,
    required String date,
    String? note,
  }) async {
    await _cycleRepository.reconcileIfNeeded();
    return _db.transaction(() async {
      final existingRow = await _db.transactionsDao.getTransactionById(id);
      if (existingRow == null) {
        throw const InvalidTransactionException('Transaction not found.');
      }
      final existing = _toDomain(existingRow);
      if (existing.type == TransactionType.fixedPayment) {
        throw const InvalidTransactionException(
          'Fixed payments must be updated through FixedExpenseRepository.',
        );
      }

      final cycleRow = await _db.cyclesDao.getCycleById(existing.cycleId);
      if (cycleRow == null || cycleRow.status != CycleStatus.active.dbValue) {
        throw const ClosedCycleException();
      }

      // Editing opening_balance to 0 deletes the record rather than storing 0.
      if (existing.type == TransactionType.openingBalance && amount == 0) {
        await _db.transactionsDao.deleteTransactionById(id);
        return null;
      }

      if (amount <= 0) {
        throw const InvalidTransactionException(
          'Amount must be greater than zero.',
        );
      }

      final localToday = _clock.localToday();
      _validateDateBounds(
        date: date,
        cycleStartDate: cycleRow.startDate,
        cycleEndDate: cycleRow.endDate,
        localToday: localToday,
      );

      final resolvedCategoryId = switch (existing.type) {
        TransactionType.income => await _requireCategoryId(
          categoryId,
          CategoryKind.incomeSource,
        ),
        TransactionType.variableExpense => await _requireCategoryId(
          categoryId,
          CategoryKind.expense,
        ),
        TransactionType.openingBalance ||
        TransactionType.carriedBalance => null,
        TransactionType.fixedPayment => null,
      };

      final nowMs = _clock.nowUtcMs();
      await _db.transactionsDao.updateTransactionById(
        id,
        TransactionsCompanion(
          amount: Value(amount),
          categoryId: Value(resolvedCategoryId),
          date: Value(date),
          note: Value(_normalizeNote(note)),
          updatedAt: Value(nowMs),
        ),
      );
      final updated = await _db.transactionsDao.getTransactionById(id);
      return _toDomain(updated!);
    });
  }

  Future<void> deleteTransaction(int id) async {
    await _cycleRepository.reconcileIfNeeded();
    await _db.transaction(() async {
      final existingRow = await _db.transactionsDao.getTransactionById(id);
      if (existingRow == null) {
        throw const InvalidTransactionException('Transaction not found.');
      }
      final existing = _toDomain(existingRow);
      if (existing.type == TransactionType.fixedPayment) {
        throw const InvalidTransactionException(
          'Fixed payments must be deleted through FixedExpenseRepository.',
        );
      }

      final cycleRow = await _db.cyclesDao.getCycleById(existing.cycleId);
      if (cycleRow == null || cycleRow.status != CycleStatus.active.dbValue) {
        throw const ClosedCycleException();
      }

      // Deleting a transaction never resets cycles.dates_locked.
      await _db.transactionsDao.deleteTransactionById(id);
    });
  }

  Future<MoneyTransaction> _insertStandardTransaction({
    required TransactionType type,
    required CategoryKind? expectedCategoryKind,
    required int amount,
    required int? categoryId,
    required String date,
    required String? note,
  }) async {
    final activeCycle = await _cycleRepository.reconcileIfNeeded();
    if (activeCycle == null) {
      throw const NoActiveCycleException();
    }

    return _db.transaction(() async {
      if (amount <= 0) {
        throw const InvalidTransactionException(
          'Amount must be greater than zero.',
        );
      }

      final localToday = _clock.localToday();
      _validateDateBounds(
        date: date,
        cycleStartDate: activeCycle.startDate,
        cycleEndDate: activeCycle.endDate,
        localToday: localToday,
      );

      final resolvedCategoryId = expectedCategoryKind == null
          ? null
          : await _requireCategoryId(categoryId, expectedCategoryKind);

      final nowMs = _clock.nowUtcMs();
      final id = await _db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          cycleId: activeCycle.id,
          type: type.dbValue,
          amount: amount,
          categoryId: Value(resolvedCategoryId),
          occurrenceId: const Value(null),
          date: date,
          note: Value(_normalizeNote(note)),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );

      await _db.cyclesDao.markDatesLocked(
        cycleId: activeCycle.id,
        updatedAtUtcMs: nowMs,
      );

      final created = await _db.transactionsDao.getTransactionById(id);
      return _toDomain(created!);
    });
  }

  Future<int> _requireCategoryId(int? categoryId, CategoryKind kind) async {
    if (categoryId == null) {
      throw const InvalidTransactionException('Category is required.');
    }
    final category = await _db.categoriesDao.getCategoryById(categoryId);
    if (category == null || category.kind != kind.dbValue) {
      throw const InvalidTransactionException('Invalid category selected.');
    }
    return categoryId;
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
        'Transaction date must be within the active cycle and not in the future.',
      );
    }
  }

  static String? _normalizeNote(String? note) {
    final trimmed = note?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static MoneyTransaction _toDomain(TransactionRow row) {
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
}
