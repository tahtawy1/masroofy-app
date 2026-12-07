import 'package:drift/drift.dart';

/// Drift table definition for `categories` (income sources & expense categories).
@DataClassName('CategoryRow')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  List<String> get customConstraints => const [
    "CHECK (kind IN ('income_source', 'expense'))",
    'UNIQUE (kind, name COLLATE NOCASE)',
  ];
}
