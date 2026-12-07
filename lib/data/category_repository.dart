import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;

import '../core/database/app_database.dart';
import '../domain/exceptions/domain_exceptions.dart';
import '../domain/models/category.dart';
import '../domain/time/clock.dart';

/// Concrete repository for `categories` (income sources & expense categories).
class CategoryRepository {
  CategoryRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  Stream<List<Category>> watchCategories({
    CategoryKind? kind,
    bool includeArchived = false,
  }) {
    return _db.categoriesDao
        .watchCategories(kind: kind?.dbValue, includeArchived: includeArchived)
        .map((rows) => rows.map(_toDomain).toList(growable: false));
  }

  Future<Category?> getCategoryById(int id) async {
    final row = await _db.categoriesDao.getCategoryById(id);
    return row == null ? null : _toDomain(row);
  }

  Future<Category> createCategory({
    required String name,
    required CategoryKind kind,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const InvalidTransactionException('Category name cannot be empty.');
    }

    final nowMs = _clock.nowUtcMs();
    try {
      final id = await _db.categoriesDao.insertCategory(
        CategoriesCompanion.insert(
          name: trimmed,
          kind: kind.dbValue,
          isDefault: const Value(false),
          isArchived: const Value(false),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
      final created = await _db.categoriesDao.getCategoryById(id);
      return _toDomain(created!);
    } on SqliteException catch (e) {
      if (_isUniqueConstraint(e)) {
        throw const DuplicateCategoryException();
      }
      rethrow;
    }
  }

  Future<Category> renameCategory(int id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      throw const InvalidTransactionException('Category name cannot be empty.');
    }

    final existing = await _db.categoriesDao.getCategoryById(id);
    if (existing == null) {
      throw const InvalidTransactionException('Category not found.');
    }

    final nowMs = _clock.nowUtcMs();
    try {
      await _db.categoriesDao.updateCategoryById(
        id,
        CategoriesCompanion(name: Value(trimmed), updatedAt: Value(nowMs)),
      );
      final updated = await _db.categoriesDao.getCategoryById(id);
      return _toDomain(updated!);
    } on SqliteException catch (e) {
      if (_isUniqueConstraint(e)) {
        throw const DuplicateCategoryException();
      }
      rethrow;
    }
  }

  Future<Category> setArchived(int id, {required bool isArchived}) async {
    final existing = await _db.categoriesDao.getCategoryById(id);
    if (existing == null) {
      throw const InvalidTransactionException('Category not found.');
    }

    final nowMs = _clock.nowUtcMs();
    await _db.categoriesDao.updateCategoryById(
      id,
      CategoriesCompanion(
        isArchived: Value(isArchived),
        updatedAt: Value(nowMs),
      ),
    );
    final updated = await _db.categoriesDao.getCategoryById(id);
    return _toDomain(updated!);
  }

  Future<void> deleteCategoryIfUnused(int id) async {
    await _db.transaction(() async {
      final existing = await _db.categoriesDao.getCategoryById(id);
      if (existing == null) {
        throw const InvalidTransactionException('Category not found.');
      }
      final isReferenced = await _db.categoriesDao.isCategoryReferenced(id);
      if (isReferenced) {
        throw const ReferencedEntityException(
          'Category cannot be deleted because it is referenced by existing records.',
        );
      }
      await _db.categoriesDao.deleteCategoryById(id);
    });
  }

  static bool _isUniqueConstraint(SqliteException e) {
    return e.extendedResultCode == 2067 ||
        e.resultCode == 19 && e.message.toUpperCase().contains('UNIQUE');
  }

  static Category _toDomain(CategoryRow row) {
    return Category(
      id: row.id,
      name: row.name,
      kind: CategoryKind.fromDb(row.kind),
      isDefault: row.isDefault,
      isArchived: row.isArchived,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}
