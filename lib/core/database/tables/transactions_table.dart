import 'package:drift/drift.dart';

import 'categories_table.dart';
import 'cycles_table.dart';
import 'fixed_occurrences_table.dart';

/// Drift table definition for `transactions`.
@DataClassName('TransactionRow')
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get cycleId =>
      integer().references(Cycles, #id, onDelete: KeyAction.restrict)();
  TextColumn get type => text()();
  IntColumn get amount => integer()();
  IntColumn get categoryId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.restrict,
  )();
  IntColumn get occurrenceId => integer().nullable().references(
    FixedOccurrences,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get date => text()();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  List<String> get customConstraints => const [
    "CHECK (type IN ('opening_balance', 'income', 'carried_balance', 'variable_expense', 'fixed_payment'))",
    'CHECK (amount > 0)',
    '''
    CHECK (
      (type IN ('income', 'variable_expense') AND category_id IS NOT NULL AND occurrence_id IS NULL) OR
      (type IN ('opening_balance', 'carried_balance') AND category_id IS NULL AND occurrence_id IS NULL) OR
      (type = 'fixed_payment' AND occurrence_id IS NOT NULL AND category_id IS NULL)
    )
    ''',
  ];
}
