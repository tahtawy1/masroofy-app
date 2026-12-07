import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/categories_table.dart';
import '../tables/fixed_occurrences_table.dart';
import '../tables/fixed_templates_table.dart';
import '../tables/transactions_table.dart';

part 'categories_dao.g.dart';

/// Persistence-only DAO for `categories`.
@DriftAccessor(
  tables: [Categories, FixedTemplates, FixedOccurrences, Transactions],
)
class CategoriesDao extends DatabaseAccessor<AppDatabase>
    with _$CategoriesDaoMixin {
  CategoriesDao(super.db);

  Stream<List<CategoryRow>> watchCategories({
    String? kind,
    bool includeArchived = false,
  }) {
    final query = select(categories);
    if (kind != null) {
      query.where((t) => t.kind.equals(kind));
    }
    if (!includeArchived) {
      query.where((t) => t.isArchived.equals(false));
    }
    query.orderBy([(t) => OrderingTerm.asc(t.id)]);
    return query.watch();
  }

  Future<CategoryRow?> getCategoryById(int id) {
    return (select(
      categories,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<int> insertCategory(CategoriesCompanion companion) {
    return into(categories).insert(companion);
  }

  Future<int> updateCategoryById(int id, CategoriesCompanion companion) {
    return (update(categories)..where((t) => t.id.equals(id))).write(companion);
  }

  Future<bool> isCategoryReferenced(int id) async {
    final txCountExp = transactions.id.count();
    final txRow =
        await (selectOnly(transactions)
              ..addColumns([txCountExp])
              ..where(transactions.categoryId.equals(id)))
            .getSingle();
    if ((txRow.read(txCountExp) ?? 0) > 0) return true;

    final tplCountExp = fixedTemplates.id.count();
    final tplRow =
        await (selectOnly(fixedTemplates)
              ..addColumns([tplCountExp])
              ..where(fixedTemplates.categoryId.equals(id)))
            .getSingle();
    if ((tplRow.read(tplCountExp) ?? 0) > 0) return true;

    final occCountExp = fixedOccurrences.id.count();
    final occRow =
        await (selectOnly(fixedOccurrences)
              ..addColumns([occCountExp])
              ..where(fixedOccurrences.categoryId.equals(id)))
            .getSingle();
    return (occRow.read(occCountExp) ?? 0) > 0;
  }

  Future<int> deleteCategoryById(int id) {
    return (delete(categories)..where((t) => t.id.equals(id))).go();
  }
}
