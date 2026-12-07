import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofy_app/core/database/app_database.dart';
import 'package:masroofy_app/data/category_repository.dart';
import 'package:masroofy_app/data/cycle_repository.dart';
import 'package:masroofy_app/data/fixed_expense_repository.dart';
import 'package:masroofy_app/data/transaction_repository.dart';
import 'package:masroofy_app/domain/models/category.dart';
import 'package:masroofy_app/domain/models/fixed_occurrence.dart';
import 'package:masroofy_app/domain/time/clock.dart';
import 'package:path/path.dart' as p;

final class _FixedClock implements Clock {
  const _FixedClock(this.today);

  final String today;

  @override
  String localToday() => today;

  @override
  int nowUtcMs() => 1796601600000;
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('masroofy_db_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test(
    'persists cycles, categories, templates, occurrences, and integer piastres across DB close and reopen',
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final dbFile = File(p.join(tempDir.path, 'masroofy_persist.sqlite'));
      const clock = _FixedClock('2026-12-15');

      // Session 1: Create records and close DB.
      final db1 = AppDatabase.forTesting(NativeDatabase(dbFile));
      final catRepo1 = CategoryRepository(db1, clock);
      final cycleRepo1 = CycleRepository(db1, clock);
      final txRepo1 = TransactionRepository(db1, cycleRepo1, clock);
      final fixedRepo1 = FixedExpenseRepository(db1, cycleRepo1, clock);

      final customCat = await catRepo1.createCategory(
        name: 'Gym',
        kind: CategoryKind.expense,
      );
      final tpl = await fixedRepo1.createTemplate(
        name: 'Monthly Membership',
        defaultAmount: 50050, // 500.50 EGP
        categoryId: customCat.id,
        dueDay: 18,
      );
      final cycle = await cycleRepo1.createFirstCycle(
        startDate: '2026-12-15',
        endDate: '2026-12-31',
        openingBalancePiastres: 150075, // 1500.75 EGP
      );
      await txRepo1.addVariableExpense(
        amount: 2525, // 25.25 EGP
        categoryId: customCat.id,
        date: '2026-12-15',
        note: 'Protein',
      );
      final occs1 = await fixedRepo1.watchOccurrencesWithPaid(cycle.id).first;
      await fixedRepo1.recordPayment(
        occurrenceId: occs1.first.occurrence.id,
        amount: 30025, // 300.25 EGP
        date: '2026-12-15',
      );
      await db1.close();

      // Session 2: Reopen the same file-backed SQLite database and verify everything survived.
      final db2 = AppDatabase.forTesting(NativeDatabase(dbFile));
      addTearDown(db2.close);

      final versionRow = await db2
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(versionRow.read<int>('user_version'), 1);

      final fkRow = await db2.customSelect('PRAGMA foreign_keys').getSingle();
      expect(fkRow.read<int>('foreign_keys'), 1);

      final cycleRepo2 = CycleRepository(db2, clock);
      final txRepo2 = TransactionRepository(db2, cycleRepo2, clock);
      final fixedRepo2 = FixedExpenseRepository(db2, cycleRepo2, clock);

      final reopenedCycle = await cycleRepo2.getActiveCycle();
      expect(reopenedCycle, isNotNull);
      expect(reopenedCycle!.id, cycle.id);
      expect(reopenedCycle.datesLocked, isTrue);

      final reopenedTxs = await txRepo2
          .watchTransactionsForCycle(cycle.id)
          .first;
      expect(reopenedTxs.length, 3);
      expect(reopenedTxs.map((t) => t.amount).toSet(), {150075, 2525, 30025});

      final reopenedOccs = await fixedRepo2
          .watchOccurrencesWithPaid(cycle.id)
          .first;
      expect(reopenedOccs.length, 1);
      expect(reopenedOccs.first.occurrence.templateId, tpl.id);
      expect(reopenedOccs.first.occurrence.expectedAmount, 50050);
      expect(reopenedOccs.first.paidAmount, 30025);
      expect(reopenedOccs.first.remainingAmount, 20025);
      expect(reopenedOccs.first.occurrence.status, OccurrenceStatus.pending);
    },
  );
}
