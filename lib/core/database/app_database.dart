import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'daos/categories_dao.dart';
import 'daos/cycles_dao.dart';
import 'daos/fixed_expenses_dao.dart';
import 'daos/transactions_dao.dart';
import 'tables/categories_table.dart';
import 'tables/cycles_table.dart';
import 'tables/fixed_occurrences_table.dart';
import 'tables/fixed_templates_table.dart';
import 'tables/transactions_table.dart';

part 'app_database.g.dart';

/// Note: We name Drift data classes with `Row` suffix (or `@DataClassName`)
/// for `Categories`, `FixedTemplates`, `FixedOccurrences`, and `Transactions`
/// so they never collide with pure domain models in `lib/domain/models/`.
@DriftDatabase(
  tables: [Cycles, Categories, FixedTemplates, FixedOccurrences, Transactions],
  daos: [CyclesDao, CategoriesDao, FixedExpensesDao, TransactionsDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
    onCreate: (Migrator m) async {
      await m.createAll();
      await _createCustomIndexes();
      await _seedDefaultCategories();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      // Step-by-step non-destructive migrations go here for schemaVersion > 1.
    },
  );

  Future<void> _createCustomIndexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_cycles_single_active '
      "ON cycles(status) WHERE status = 'active'",
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_fixed_templates_is_active '
      'ON fixed_templates(is_active)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_fixed_occurrences_cycle_status '
      'ON fixed_occurrences(cycle_id, status)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_transactions_single_opening_balance '
      "ON transactions(type) WHERE type = 'opening_balance'",
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_transactions_cycle_type '
      'ON transactions(cycle_id, type)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_transactions_cycle_date '
      'ON transactions(cycle_id, date)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_transactions_occurrence_id '
      'ON transactions(occurrence_id)',
    );
  }

  Future<void> _seedDefaultCategories() async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    const incomeSources = ['Salary', 'Freelance', 'Allowance', 'Gift', 'Other'];
    const expenseCategories = [
      'Food',
      'Transportation',
      'Shopping',
      'Entertainment',
      'Education',
      'Health',
      'Bills',
      'Other',
    ];

    await batch((b) {
      for (final name in incomeSources) {
        b.insert(
          categories,
          CategoriesCompanion.insert(
            name: name,
            kind: 'income_source',
            isDefault: const Value(true),
            isArchived: const Value(false),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
      for (final name in expenseCategories) {
        b.insert(
          categories,
          CategoriesCompanion.insert(
            name: name,
            kind: 'expense',
            isDefault: const Value(true),
            isArchived: const Value(false),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'masroofy.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
