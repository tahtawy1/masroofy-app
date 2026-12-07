import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/fixed_occurrences_table.dart';
import '../tables/fixed_templates_table.dart';
import '../tables/transactions_table.dart';

part 'fixed_expenses_dao.g.dart';

/// Persistence-only DAO for `fixed_templates` and `fixed_occurrences`.
@DriftAccessor(tables: [FixedTemplates, FixedOccurrences, Transactions])
class FixedExpensesDao extends DatabaseAccessor<AppDatabase>
    with _$FixedExpensesDaoMixin {
  FixedExpensesDao(super.db);

  Stream<List<FixedTemplateRow>> watchTemplates() {
    return (select(
      fixedTemplates,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).watch();
  }

  Future<List<FixedTemplateRow>> getActiveTemplates() {
    return (select(fixedTemplates)
          ..where((t) => t.isActive.equals(true))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  Future<FixedTemplateRow?> getTemplateById(int id) {
    return (select(
      fixedTemplates,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<int> insertTemplate(FixedTemplatesCompanion companion) {
    return into(fixedTemplates).insert(companion);
  }

  Future<int> updateTemplateById(int id, FixedTemplatesCompanion companion) {
    return (update(
      fixedTemplates,
    )..where((t) => t.id.equals(id))).write(companion);
  }

  Future<bool> hasTemplateGeneratedOccurrences(int templateId) async {
    final countExp = fixedOccurrences.id.count();
    final row =
        await (selectOnly(fixedOccurrences)
              ..addColumns([countExp])
              ..where(fixedOccurrences.templateId.equals(templateId)))
            .getSingle();
    return (row.read(countExp) ?? 0) > 0;
  }

  Future<int> deleteTemplateById(int id) {
    return (delete(fixedTemplates)..where((t) => t.id.equals(id))).go();
  }

  Future<int> insertOccurrence(FixedOccurrencesCompanion companion) {
    return into(fixedOccurrences).insert(companion);
  }

  Future<List<FixedOccurrenceRow>> getOccurrencesForCycle(int cycleId) {
    return (select(fixedOccurrences)
          ..where((t) => t.cycleId.equals(cycleId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  Stream<List<FixedOccurrenceRow>> watchOccurrencesForCycle(int cycleId) {
    return (select(fixedOccurrences)
          ..where((t) => t.cycleId.equals(cycleId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  Future<FixedOccurrenceRow?> getOccurrenceById(int id) {
    return (select(
      fixedOccurrences,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<int> updateOccurrenceById(
    int id,
    FixedOccurrencesCompanion companion,
  ) {
    return (update(
      fixedOccurrences,
    )..where((t) => t.id.equals(id))).write(companion);
  }

  Future<int> sumPaymentsForOccurrence(int occurrenceId) async {
    final sumExp = transactions.amount.sum();
    final row =
        await (selectOnly(transactions)
              ..addColumns([sumExp])
              ..where(
                transactions.occurrenceId.equals(occurrenceId) &
                    transactions.type.equals('fixed_payment'),
              ))
            .getSingle();
    return row.read(sumExp) ?? 0;
  }

  Stream<List<TransactionRow>> watchFixedPaymentsForCycle(int cycleId) {
    return (select(transactions)..where(
          (t) => t.cycleId.equals(cycleId) & t.type.equals('fixed_payment'),
        ))
        .watch();
  }
}
