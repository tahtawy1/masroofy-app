import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofy_app/core/database/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('AppDatabase schema, constraints, and seeding', () {
    test(
      'enables PRAGMA foreign_keys = ON and seeds default categories only',
      () async {
        final pragma = await db.customSelect('PRAGMA foreign_keys').getSingle();
        expect(pragma.read<int>('foreign_keys'), 1);

        final allCategories = await db.select(db.categories).get();
        final incomeSources = allCategories
            .where((c) => c.kind == 'income_source')
            .map((c) => c.name)
            .toList();
        final expenseCats = allCategories
            .where((c) => c.kind == 'expense')
            .map((c) => c.name)
            .toList();

        expect(incomeSources, [
          'Salary',
          'Freelance',
          'Allowance',
          'Gift',
          'Other',
        ]);
        expect(expenseCats, [
          'Food',
          'Transportation',
          'Shopping',
          'Entertainment',
          'Education',
          'Health',
          'Bills',
          'Other',
        ]);
        expect(
          allCategories.every((c) => c.isDefault && !c.isArchived),
          isTrue,
        );

        // No sample transactions or cycles seeded.
        expect(await db.select(db.cycles).get(), isEmpty);
        expect(await db.select(db.transactions).get(), isEmpty);
      },
    );

    test('enforces single active cycle and cycle CHECK constraints', () async {
      await db.cyclesDao.insertCycle(
        CyclesCompanion.insert(
          startDate: '2026-12-01',
          endDate: '2026-12-31',
          status: 'active',
          createdAt: 1,
          updatedAt: 1,
        ),
      );

      // Second active cycle violates partial unique index.
      await expectLater(
        () => db.cyclesDao.insertCycle(
          CyclesCompanion.insert(
            startDate: '2027-01-01',
            endDate: '2027-01-31',
            status: 'active',
            createdAt: 2,
            updatedAt: 2,
          ),
        ),
        throwsA(isA<SqliteException>()),
      );

      // start_date > end_date violates CHECK.
      await expectLater(
        () => db.cyclesDao.insertCycle(
          CyclesCompanion.insert(
            startDate: '2027-02-10',
            endDate: '2027-02-01',
            status: 'closed',
            closedAt: const Value(2),
            createdAt: 2,
            updatedAt: 2,
          ),
        ),
        throwsA(isA<SqliteException>()),
      );

      // status = 'closed' without closed_at violates CHECK.
      await expectLater(
        () => db.cyclesDao.insertCycle(
          CyclesCompanion.insert(
            startDate: '2026-11-01',
            endDate: '2026-11-30',
            status: 'closed',
            createdAt: 2,
            updatedAt: 2,
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test(
      'enforces case-insensitive category uniqueness and fixed template CHECKs',
      () async {
        // 'food' collides with seeded 'Food' in expense kind.
        await expectLater(
          () => db.categoriesDao.insertCategory(
            CategoriesCompanion.insert(
              name: 'food',
              kind: 'expense',
              createdAt: 1,
              updatedAt: 1,
            ),
          ),
          throwsA(isA<SqliteException>()),
        );

        final expenseCat = (await db.select(db.categories).get()).firstWhere(
          (c) => c.kind == 'expense',
        );

        // default_amount <= 0 violates CHECK.
        await expectLater(
          () => db.fixedExpensesDao.insertTemplate(
            FixedTemplatesCompanion.insert(
              name: 'Zero',
              defaultAmount: 0,
              categoryId: expenseCat.id,
              createdAt: 1,
              updatedAt: 1,
            ),
          ),
          throwsA(isA<SqliteException>()),
        );

        // due_day = 32 violates CHECK.
        await expectLater(
          () => db.fixedExpensesDao.insertTemplate(
            FixedTemplatesCompanion.insert(
              name: 'Invalid day',
              defaultAmount: 1000,
              categoryId: expenseCat.id,
              dueDay: const Value(32),
              createdAt: 1,
              updatedAt: 1,
            ),
          ),
          throwsA(isA<SqliteException>()),
        );
      },
    );

    test(
      'enforces single opening_balance, structural CHECK, and ON DELETE RESTRICT',
      () async {
        final cycleId = await db.cyclesDao.insertCycle(
          CyclesCompanion.insert(
            startDate: '2026-12-01',
            endDate: '2026-12-31',
            status: 'active',
            createdAt: 1,
            updatedAt: 1,
          ),
        );
        final expenseCat = (await db.select(db.categories).get()).firstWhere(
          (c) => c.kind == 'expense',
        );

        // Insert valid opening_balance.
        await db.transactionsDao.insertTransaction(
          TransactionsCompanion.insert(
            cycleId: cycleId,
            type: 'opening_balance',
            amount: 10000,
            date: '2026-12-01',
            createdAt: 1,
            updatedAt: 1,
          ),
        );

        // Second opening_balance violates partial unique index.
        await expectLater(
          () => db.transactionsDao.insertTransaction(
            TransactionsCompanion.insert(
              cycleId: cycleId,
              type: 'opening_balance',
              amount: 5000,
              date: '2026-12-02',
              createdAt: 2,
              updatedAt: 2,
            ),
          ),
          throwsA(isA<SqliteException>()),
        );

        // income without category_id violates structural CHECK.
        await expectLater(
          () => db.transactionsDao.insertTransaction(
            TransactionsCompanion.insert(
              cycleId: cycleId,
              type: 'income',
              amount: 5000,
              date: '2026-12-02',
              createdAt: 2,
              updatedAt: 2,
            ),
          ),
          throwsA(isA<SqliteException>()),
        );

        // Insert valid variable_expense, then verify ON DELETE RESTRICT on category and cycle.
        await db.transactionsDao.insertTransaction(
          TransactionsCompanion.insert(
            cycleId: cycleId,
            type: 'variable_expense',
            amount: 2500,
            categoryId: Value(expenseCat.id),
            date: '2026-12-02',
            createdAt: 2,
            updatedAt: 2,
          ),
        );

        await expectLater(
          () => db.categoriesDao.deleteCategoryById(expenseCat.id),
          throwsA(isA<SqliteException>()),
        );
        await expectLater(
          () => (db.delete(db.cycles)..where((t) => t.id.equals(cycleId))).go(),
          throwsA(isA<SqliteException>()),
        );
      },
    );
  });
}
