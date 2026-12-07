import 'package:drift/drift.dart';

/// Drift table definition for `cycles`.
class Cycles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get startDate => text().unique()();
  TextColumn get endDate => text()();
  TextColumn get status => text()();
  BoolColumn get datesLocked => boolean().withDefault(const Constant(false))();
  IntColumn get closedAt => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  List<String> get customConstraints => const [
    'CHECK (start_date <= end_date)',
    "CHECK (status IN ('active', 'closed'))",
    "CHECK ((status = 'active' AND closed_at IS NULL) OR (status = 'closed' AND closed_at IS NOT NULL))",
  ];
}
