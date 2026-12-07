import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofy_app/core/database/app_database.dart';
import 'package:masroofy_app/data/category_repository.dart';
import 'package:masroofy_app/data/cycle_repository.dart';
import 'package:masroofy_app/data/fixed_expense_repository.dart';
import 'package:masroofy_app/data/transaction_repository.dart';
import 'package:masroofy_app/domain/exceptions/domain_exceptions.dart';
import 'package:masroofy_app/domain/models/category.dart';
import 'package:masroofy_app/domain/models/fixed_occurrence.dart';
import 'package:masroofy_app/domain/time/clock.dart';

final class _MutableFakeClock implements Clock {
  _MutableFakeClock(this.today);

  String today;
  int utcMs = 1796000000000;

  @override
  String localToday() => today;

  @override
  int nowUtcMs() {
    utcMs += 1000;
    return utcMs;
  }
}

void main() {
  late AppDatabase db;
  late _MutableFakeClock clock;
  late CategoryRepository categoryRepo;
  late CycleRepository cycleRepo;
  late TransactionRepository txRepo;
  late FixedExpenseRepository fixedRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    clock = _MutableFakeClock('2026-12-15');
    categoryRepo = CategoryRepository(db, clock);
    cycleRepo = CycleRepository(db, clock);
    txRepo = TransactionRepository(db, cycleRepo, clock);
    fixedRepo = FixedExpenseRepository(db, cycleRepo, clock);
  });

  tearDown(() async {
    await db.close();
  });

  group('CategoryRepository', () {
    test(
      'supports create, case-insensitive duplicate guard, rename, archive, and unused-only delete',
      () async {
        final created = await categoryRepo.createCategory(
          name: 'Coffee',
          kind: CategoryKind.expense,
        );

        await expectLater(
          () => categoryRepo.createCategory(
            name: 'coffee',
            kind: CategoryKind.expense,
          ),
          throwsA(isA<DuplicateCategoryException>()),
        );

        final renamed = await categoryRepo.renameCategory(created.id, 'Cafes');
        expect(renamed.name, 'Cafes');

        await categoryRepo.setArchived(created.id, isArchived: true);
        final activeOnly = await categoryRepo
            .watchCategories(kind: CategoryKind.expense, includeArchived: false)
            .first;
        expect(activeOnly.any((c) => c.id == created.id), isFalse);

        final withArchived = await categoryRepo
            .watchCategories(kind: CategoryKind.expense, includeArchived: true)
            .first;
        expect(withArchived.any((c) => c.id == created.id), isTrue);

        // Unused category deletes cleanly.
        await categoryRepo.deleteCategoryIfUnused(created.id);
        expect(await categoryRepo.getCategoryById(created.id), isNull);

        // Referenced category cannot be deleted.
        await cycleRepo.createFirstCycle(
          startDate: '2026-12-15',
          endDate: '2026-12-31',
        );
        final food =
            (await categoryRepo
                    .watchCategories(kind: CategoryKind.expense)
                    .first)
                .firstWhere((c) => c.name == 'Food');
        await txRepo.addVariableExpense(
          amount: 5000,
          categoryId: food.id,
          date: '2026-12-15',
        );
        await expectLater(
          () => categoryRepo.deleteCategoryIfUnused(food.id),
          throwsA(isA<ReferencedEntityException>()),
        );
      },
    );
  });

  group('CycleRepository & TransactionRepository', () {
    test(
      '0 EGP opening balance leaves dates unlocked; transaction locks dates permanently even after deletion',
      () async {
        final cycle = await cycleRepo.createFirstCycle(
          startDate: '2026-12-15',
          endDate: '2026-12-20',
          openingBalancePiastres: 0,
        );
        expect(cycle.datesLocked, isFalse);

        final updated = await cycleRepo.updateFirstCycleDates(
          cycleId: cycle.id,
          startDate: '2026-12-14',
          endDate: '2026-12-20',
        );
        expect(updated.startDate, '2026-12-14');

        final carried = await txRepo.addCarriedBalance(
          amount: 10000,
          date: '2026-12-15',
          note: 'Manual carry',
        );
        final lockedCycle = await cycleRepo.getCycleById(cycle.id);
        expect(lockedCycle!.datesLocked, isTrue);

        // Deleting the transaction must NOT unlock first-cycle dates.
        await txRepo.deleteTransaction(carried.id);
        final stillLocked = await cycleRepo.getCycleById(cycle.id);
        expect(stillLocked!.datesLocked, isTrue);

        await expectLater(
          () => cycleRepo.updateFirstCycleDates(
            cycleId: cycle.id,
            startDate: '2026-12-13',
            endDate: '2026-12-20',
          ),
          throwsA(isA<LockedCycleDatesException>()),
        );
      },
    );

    test(
      'enforces date bounds, allows multiple carried_balance and negative wallet, and handles gap & skipped months',
      () async {
        final food =
            (await categoryRepo
                    .watchCategories(kind: CategoryKind.expense)
                    .first)
                .firstWhere((c) => c.name == 'Food');
        final tpl = await fixedRepo.createTemplate(
          name: 'Rent',
          defaultAmount: 100000,
          categoryId: food.id,
          dueDay: 31,
        );

        final c1 = await cycleRepo.createFirstCycle(
          startDate: '2026-12-15',
          endDate: '2026-12-20',
          openingBalancePiastres: 5000,
        );
        expect(c1.datesLocked, isTrue);

        // Multiple carried_balance rows allowed.
        await txRepo.addCarriedBalance(amount: 2000, date: '2026-12-15');
        await txRepo.addCarriedBalance(amount: 3000, date: '2026-12-15');

        // Negative wallet balance allowed.
        await txRepo.addVariableExpense(
          amount: 20000,
          categoryId: food.id,
          date: '2026-12-15',
        );

        // Out-of-bounds date rejected.
        await expectLater(
          () => txRepo.addVariableExpense(
            amount: 1000,
            categoryId: food.id,
            date: '2026-12-16', // > localToday (2026-12-15)
          ),
          throwsA(isA<InvalidTransactionException>()),
        );

        // Advance Clock into post-first-cycle gap (2026-12-25).
        clock.today = '2026-12-25';
        expect(await cycleRepo.reconcileIfNeeded(), isNull);
        await expectLater(
          () => txRepo.addCarriedBalance(amount: 1000, date: '2026-12-25'),
          throwsA(isA<NoActiveCycleException>()),
        );

        // Advance Clock to April 2027 (skipping Jan, Feb, Mar).
        clock.today = '2027-04-10';
        final aprilCycle = await cycleRepo.reconcileIfNeeded();
        expect(aprilCycle, isNotNull);
        expect(aprilCycle!.startDate, '2027-04-01');
        expect(aprilCycle.endDate, '2027-04-30');

        // Idempotent re-reconcile.
        final aprilAgain = await cycleRepo.reconcileIfNeeded();
        expect(aprilAgain!.id, aprilCycle.id);

        // Only 2 cycles exist in DB (Dec first cycle + April active cycle; Jan/Feb/Mar skipped).
        final allCycles = await db.select(db.cycles).get();
        expect(allCycles.length, 2);

        // Occurrence generated only for April (plus Dec first cycle), never for skipped months.
        final occs = await db.fixedExpensesDao.getOccurrencesForCycle(
          aprilCycle.id,
        );
        expect(occs.length, 1);
        expect(occs.first.templateId, tpl.id);
        expect(occs.first.dueDate, '2027-04-30');
      },
    );
  });

  group('FixedExpenseRepository', () {
    test(
      'supports partial pay, overpay, payment edit/delete status sync, skip/unskip, and unused-only template deletion',
      () async {
        final bills =
            (await categoryRepo
                    .watchCategories(kind: CategoryKind.expense)
                    .first)
                .firstWhere((c) => c.name == 'Bills');

        final activeTpl = await fixedRepo.createTemplate(
          name: 'Internet',
          defaultAmount: 100000,
          categoryId: bills.id,
          dueDay: 10,
        );
        final unusedTpl = await fixedRepo.createTemplate(
          name: 'Gym',
          defaultAmount: 50000,
          categoryId: bills.id,
          isActive: false,
        );

        final cycle = await cycleRepo.createFirstCycle(
          startDate: '2026-12-01',
          endDate: '2026-12-31',
        );

        // Unused template deletes cleanly; active template with occurrence cannot be deleted.
        await fixedRepo.deleteTemplateIfUnused(unusedTpl.id);
        expect(await fixedRepo.getTemplateById(unusedTpl.id), isNull);
        await expectLater(
          () => fixedRepo.deleteTemplateIfUnused(activeTpl.id),
          throwsA(isA<ReferencedEntityException>()),
        );

        // Mid-cycle template creation does NOT create current-cycle occurrence.
        await fixedRepo.createTemplate(
          name: 'Water',
          defaultAmount: 20000,
          categoryId: bills.id,
        );
        var occList = await fixedRepo.watchOccurrencesWithPaid(cycle.id).first;
        expect(occList.length, 1);
        final occ = occList.first.occurrence;

        // Partial payment (700 EGP of 1000 EGP) -> remains pending.
        final p1 = await fixedRepo.recordPayment(
          occurrenceId: occ.id,
          amount: 70000,
          date: '2026-12-10',
        );
        occList = await fixedRepo.watchOccurrencesWithPaid(cycle.id).first;
        expect(occList.first.occurrence.status, OccurrenceStatus.pending);
        expect(occList.first.paidAmount, 70000);
        expect(occList.first.remainingAmount, 30000);

        // Overpayment (500 EGP more -> 1200 total) -> status paid, remaining floored at 0.
        final p2 = await fixedRepo.recordPayment(
          occurrenceId: occ.id,
          amount: 50000,
          date: '2026-12-12',
        );
        occList = await fixedRepo.watchOccurrencesWithPaid(cycle.id).first;
        expect(occList.first.occurrence.status, OccurrenceStatus.paid);
        expect(occList.first.paidAmount, 120000);
        expect(occList.first.remainingAmount, 0);

        // Delete p2 -> reverts status from paid back to pending atomically.
        await fixedRepo.deletePayment(p2.id);
        occList = await fixedRepo.watchOccurrencesWithPaid(cycle.id).first;
        expect(occList.first.occurrence.status, OccurrenceStatus.pending);
        expect(occList.first.paidAmount, 70000);

        // Skip after partial payment keeps p1, then unskip restores pending; edit p1 to 100000 -> paid.
        await fixedRepo.skipOccurrence(occ.id);
        occList = await fixedRepo.watchOccurrencesWithPaid(cycle.id).first;
        expect(occList.first.occurrence.status, OccurrenceStatus.skipped);
        expect(occList.first.paidAmount, 70000);

        await fixedRepo.unskipOccurrence(occ.id);
        occList = await fixedRepo.watchOccurrencesWithPaid(cycle.id).first;
        expect(occList.first.occurrence.status, OccurrenceStatus.pending);

        await fixedRepo.updatePayment(
          paymentId: p1.id,
          amount: 100000,
          date: '2026-12-10',
        );
        occList = await fixedRepo.watchOccurrencesWithPaid(cycle.id).first;
        expect(occList.first.occurrence.status, OccurrenceStatus.paid);
      },
    );

    test(
      'rolls back failed transaction writes atomically without locking dates',
      () async {
        final cycle = await cycleRepo.createFirstCycle(
          startDate: '2026-12-15',
          endDate: '2026-12-20',
          openingBalancePiastres: 0,
        );
        expect(cycle.datesLocked, isFalse);

        await expectLater(
          () => txRepo.addVariableExpense(
            amount: 5000,
            categoryId: 999999,
            date: '2026-12-15',
          ),
          throwsA(isA<InvalidTransactionException>()),
        );

        final refreshed = await cycleRepo.getCycleById(cycle.id);
        expect(refreshed!.datesLocked, isFalse);
        expect(await txRepo.watchTransactionsForCycle(cycle.id).first, isEmpty);
      },
    );

    test(
      'supports Opening Balance create, update, delete, 0 EGP omission, permanent date lock, and first-cycle-only restriction',
      () async {
        final firstCycle = await cycleRepo.createFirstCycle(
          startDate: '2026-12-15',
          endDate: '2026-12-31',
          openingBalancePiastres: 0,
        );
        expect(firstCycle.datesLocked, isFalse);

        // 0 EGP creates no row and leaves dates unlocked.
        final zeroOb = await txRepo.addOpeningBalance(
          amount: 0,
          date: '2026-12-15',
        );
        expect(zeroOb, isNull);
        expect(
          (await cycleRepo.getCycleById(firstCycle.id))!.datesLocked,
          isFalse,
        );
        expect(
          await txRepo.watchTransactionsForCycle(firstCycle.id).first,
          isEmpty,
        );

        // > 0 EGP creates opening_balance and permanently locks first-cycle dates.
        final createdOb = await txRepo.addOpeningBalance(
          amount: 100000,
          date: '2026-12-15',
          note: 'Initial cash',
        );
        expect(createdOb, isNotNull);
        expect(createdOb!.amount, 100000);
        expect(
          (await cycleRepo.getCycleById(firstCycle.id))!.datesLocked,
          isTrue,
        );

        // Second opening_balance is rejected.
        await expectLater(
          () => txRepo.addOpeningBalance(amount: 5000, date: '2026-12-15'),
          throwsA(isA<InvalidTransactionException>()),
        );

        // Updating opening_balance > 0 works.
        final updatedOb = await txRepo.updateTransaction(
          id: createdOb.id,
          amount: 125000,
          date: '2026-12-15',
          note: 'Updated cash',
        );
        expect(updatedOb, isNotNull);
        expect(updatedOb!.amount, 125000);

        // Updating opening_balance to 0 deletes the row and keeps dates_locked = true.
        final clearedOb = await txRepo.updateTransaction(
          id: createdOb.id,
          amount: 0,
          date: '2026-12-15',
        );
        expect(clearedOb, isNull);
        expect(await txRepo.getTransactionById(createdOb.id), isNull);
        expect(
          (await cycleRepo.getCycleById(firstCycle.id))!.datesLocked,
          isTrue,
        );

        // Re-create opening_balance and delete via deleteTransaction; dates_locked remains true.
        final recreatedOb = await txRepo.addOpeningBalance(
          amount: 50000,
          date: '2026-12-15',
        );
        await txRepo.deleteTransaction(recreatedOb!.id);
        expect(await txRepo.getTransactionById(recreatedOb.id), isNull);
        expect(
          (await cycleRepo.getCycleById(firstCycle.id))!.datesLocked,
          isTrue,
        );

        // Re-create once more, then advance past Dec 31 into Jan 2027 (closed first cycle).
        final finalOb = await txRepo.addOpeningBalance(
          amount: 75000,
          date: '2026-12-15',
        );
        clock.today = '2027-01-05';
        final secondCycle = await cycleRepo.reconcileIfNeeded();
        expect(secondCycle, isNotNull);

        // Cannot edit or delete opening_balance in closed first cycle.
        await expectLater(
          () => txRepo.updateTransaction(
            id: finalOb!.id,
            amount: 80000,
            date: '2026-12-15',
          ),
          throwsA(isA<ClosedCycleException>()),
        );
        await expectLater(
          () => txRepo.deleteTransaction(finalOb!.id),
          throwsA(isA<ClosedCycleException>()),
        );

        // Cannot add opening_balance in subsequent cycle (first-cycle-only restriction).
        await expectLater(
          () => txRepo.addOpeningBalance(amount: 10000, date: '2027-01-05'),
          throwsA(isA<InvalidTransactionException>()),
        );
      },
    );
  });
}
