import 'package:drift/drift.dart';

import 'categories_table.dart';
import 'cycles_table.dart';
import 'fixed_templates_table.dart';

/// Drift table definition for `fixed_occurrences`.
@DataClassName('FixedOccurrenceRow')
class FixedOccurrences extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get cycleId =>
      integer().references(Cycles, #id, onDelete: KeyAction.restrict)();
  IntColumn get templateId =>
      integer().references(FixedTemplates, #id, onDelete: KeyAction.restrict)();
  IntColumn get categoryId =>
      integer().references(Categories, #id, onDelete: KeyAction.restrict)();
  TextColumn get nameSnapshot => text()();
  IntColumn get expectedAmount => integer()();
  TextColumn get dueDate => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  List<String> get customConstraints => const [
    'CHECK (expected_amount > 0)',
    "CHECK (status IN ('pending', 'paid', 'skipped'))",
    'UNIQUE (template_id, cycle_id)',
  ];
}
