import 'package:drift/drift.dart';

import 'categories_table.dart';

/// Drift table definition for `fixed_templates`.
@DataClassName('FixedTemplateRow')
class FixedTemplates extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get defaultAmount => integer()();
  IntColumn get categoryId =>
      integer().references(Categories, #id, onDelete: KeyAction.restrict)();
  IntColumn get dueDay => integer().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  List<String> get customConstraints => const [
    'CHECK (default_amount > 0)',
    'CHECK (due_day IS NULL OR (due_day BETWEEN 1 AND 31))',
  ];
}
